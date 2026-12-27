import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart' show kWindowsToPhysicalKey;

import 'injector.dart';

/// Windows: SendInput.
class WindowsInjector extends Injector {
  static final _user = DynamicLibrary.open('user32.dll');
  static final _send = _user.lookupFunction<Uint32 Function(Uint32, Pointer<Uint8>, Int32), int Function(int, Pointer<Uint8>, int)>('SendInput');
  static final _metric = _user.lookupFunction<Int32 Function(Int32), int Function(int)>('GetSystemMetrics');
  static final _devices = _user.lookupFunction<Int32 Function(Pointer<Utf16>, Uint32, Pointer<Uint8>, Uint32), int Function(Pointer<Utf16>, int, Pointer<Uint8>, int)>('EnumDisplayDevicesW');
  static final _settings = _user.lookupFunction<Int32 Function(Pointer<Utf16>, Uint32, Pointer<Uint8>), int Function(Pointer<Utf16>, int, Pointer<Uint8>)>('EnumDisplaySettingsW');
  static final _lock = _user.lookupFunction<Int32 Function(), int Function()>('LockWorkStation');
  static final _scan = reversed(kWindowsToPhysicalKey);
  static const _size = 40;

  @override
  List<ScreenInfo> screens() {
    final out = <ScreenInfo>[];
    final dev = calloc<Uint8>(840), mode = calloc<Uint8>(220);
    try {
      for (var i = 0; ; i++) {
        (dev.cast<Uint32>()).value = 840;
        if (_devices(nullptr, i, dev, 0) == 0) break;
        final flags = (dev + 324).cast<Uint32>().value;
        if (flags & 1 == 0) continue; // Not part of the desktop
        (mode + 68).cast<Uint16>().value = 220;
        final name = (dev + 4).cast<Utf16>();
        if (_settings(name, 0xFFFFFFFF, mode) == 0) continue;
        int at(int o) => (mode + o).cast<Int32>().value;
        out.add(ScreenInfo('$i', name.toDartString().replaceFirst(r'\\.\', ''), at(76).toDouble(), at(80).toDouble(), at(172).toDouble(), at(176).toDouble(), primary: flags & 4 != 0));
      }
    } finally {
      calloc.free(dev);
      calloc.free(mode);
    }
    return out;
  }

  void _mouse(int flags, {int x = 0, int y = 0, int data = 0}) {
    final p = calloc<Uint8>(_size);
    (p + 8).cast<Int32>().value = x;
    (p + 12).cast<Int32>().value = y;
    (p + 16).cast<Int32>().value = data;
    (p + 20).cast<Uint32>().value = flags;
    _send(1, p, _size);
    calloc.free(p);
  }

  void _keyboard(int scan, int flags, [int vk = 0]) {
    final p = calloc<Uint8>(_size);
    p.cast<Uint32>().value = 1;
    (p + 8).cast<Uint16>().value = vk;
    (p + 10).cast<Uint16>().value = scan;
    (p + 12).cast<Uint32>().value = flags;
    _send(1, p, _size);
    calloc.free(p);
  }

  @override
  void move(double x, double y) {
    final s = screen;
    if (s == null) return;
    // The whole desktop measures 65536 each way.
    final l = _metric(76), t = _metric(77), w = _metric(78), h = _metric(79);
    int on(double at, int from, int size) => ((at - from) * 65536 / size + 32768 / size).floor().clamp(0, 65535);
    _mouse(0xC001, x: on(s.x + (x * (s.width - 1)).roundToDouble(), l, w), y: on(s.y + (y * (s.height - 1)).roundToDouble(), t, h));
  }

  @override
  void button(MouseKey k, bool down) => switch (k) {
        MouseKey.left => _mouse(down ? 2 : 4),
        MouseKey.right => _mouse(down ? 8 : 0x10),
        MouseKey.middle => _mouse(down ? 0x20 : 0x40),
        MouseKey.back => _mouse(down ? 0x80 : 0x100, data: 1),
        MouseKey.forward => _mouse(down ? 0x80 : 0x100, data: 2),
      };

  double _dx = 0, _dy = 0;
  @override
  void wheel(double dx, double dy) {
    // One notch is 120 here and about 100 pixels there.
    _dx += dx * 1.2;
    _dy -= dy * 1.2;
    final x = _dx.truncate(), y = _dy.truncate();
    _dx -= x;
    _dy -= y;
    if (y != 0) _mouse(0x800, data: y);
    if (x != 0) _mouse(0x1000, data: x);
  }

  @override
  void key(int usage, bool down) {
    // Pause has no single code of its own.
    if (usage == 0x70048) return _keyboard(0, down ? 0 : 2, 0x13);
    final s = _scan[usage];
    if (s != null) _keyboard(s & 0xFF, 8 | (s & 0xFF00 != 0 ? 1 : 0) | (down ? 0 : 2));
  }

  @override
  Future<void> text(String s) async {
    for (final u in s.codeUnits) {
      if (u == 10) {
        key(0x70028, true);
        key(0x70028, false);
        continue;
      }
      _keyboard(u, 4);
      _keyboard(u, 4 | 2);
    }
  }

  @override
  Future<void> lock() async => _lock();
}
