import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart' show kLinuxToPhysicalKey;

import 'injector.dart';
import 'portal.dart';

typedef _D = Pointer<Void>;

/// Linux: XTest on X11, the desktop's own remote control portal on Wayland.
abstract class LinuxInjector extends Injector {
  static Injector? open() => Platform.environment['XDG_SESSION_TYPE'] == 'wayland' || (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty ? PortalInjector() : X11Injector();
  static final codes = reversed(kLinuxToPhysicalKey);
}

class X11Injector extends Injector {
  static final _x = DynamicLibrary.open('libX11.so.6'), _xt = DynamicLibrary.open('libXtst.so.6'), _xr = DynamicLibrary.open('libXrandr.so.2');
  static final _openD = _x.lookupFunction<_D Function(Pointer<Utf8>), _D Function(Pointer<Utf8>)>('XOpenDisplay');
  static final _close = _x.lookupFunction<Int32 Function(_D), int Function(_D)>('XCloseDisplay');
  static final _flush = _x.lookupFunction<Int32 Function(_D), int Function(_D)>('XFlush');
  static final _sync = _x.lookupFunction<Int32 Function(_D, Int32), int Function(_D, int)>('XSync');
  static final _root = _x.lookupFunction<UnsignedLong Function(_D), int Function(_D)>('XDefaultRootWindow');
  static final _atom = _x.lookupFunction<Pointer<Utf8> Function(_D, UnsignedLong), Pointer<Utf8> Function(_D, int)>('XGetAtomName');
  static final _free = _x.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('XFree');
  static final _range = _x.lookupFunction<Int32 Function(_D, Pointer<Int32>, Pointer<Int32>), int Function(_D, Pointer<Int32>, Pointer<Int32>)>('XDisplayKeycodes');
  static final _map = _x.lookupFunction<Pointer<UnsignedLong> Function(_D, Uint8, Int32, Pointer<Int32>), Pointer<UnsignedLong> Function(_D, int, int, Pointer<Int32>)>('XGetKeyboardMapping');
  static final _change = _x.lookupFunction<Int32 Function(_D, Int32, Int32, Pointer<UnsignedLong>, Int32), int Function(_D, int, int, Pointer<UnsignedLong>, int)>('XChangeKeyboardMapping');
  static final _motion = _xt.lookupFunction<Int32 Function(_D, Int32, Int32, Int32, UnsignedLong), int Function(_D, int, int, int, int)>('XTestFakeMotionEvent');
  static final _button = _xt.lookupFunction<Int32 Function(_D, Uint32, Int32, UnsignedLong), int Function(_D, int, int, int)>('XTestFakeButtonEvent');
  static final _key = _xt.lookupFunction<Int32 Function(_D, Uint32, Int32, UnsignedLong), int Function(_D, int, int, int)>('XTestFakeKeyEvent');
  static final _monitors = _xr.lookupFunction<Pointer<Uint8> Function(_D, UnsignedLong, Int32, Pointer<Int32>), Pointer<Uint8> Function(_D, int, int, Pointer<Int32>)>('XRRGetMonitors');
  static final _freeMonitors = _xr.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>('XRRFreeMonitors');

  X11Injector() : _d = _openD(nullptr) {
    if (_d == nullptr) throw StateError('No display');
  }
  final _D _d;

  @override
  List<ScreenInfo> screens() {
    final n = calloc<Int32>();
    final m = _monitors(_d, _root(_d), 1, n);
    final out = <ScreenInfo>[];
    for (var i = 0; m != nullptr && i < n.value; i++) {
      final e = m + i * 56;
      final atom = e.cast<UnsignedLong>().value;
      final name = _atom(_d, atom);
      double at(int o) => (e + o).cast<Int32>().value.toDouble();
      out.add(ScreenInfo('$atom', name == nullptr ? '${i + 1}' : name.toDartString(), at(20), at(24), at(28), at(32), primary: (e + 8).cast<Int32>().value != 0));
      if (name != nullptr) _free(name.cast());
    }
    if (m != nullptr) _freeMonitors(m);
    calloc.free(n);
    return out;
  }

  @override
  void move(double x, double y) {
    final s = screen;
    if (s == null) return;
    _motion(_d, -1, (s.x + x * (s.width - 1)).round(), (s.y + y * (s.height - 1)).round(), 0);
    _flush(_d);
  }

  void _click(int b, bool down) {
    _button(_d, b, down ? 1 : 0, 0);
    _flush(_d);
  }

  @override
  void button(MouseKey k, bool down) => _click(switch (k) { MouseKey.left => 1, MouseKey.middle => 2, MouseKey.right => 3, MouseKey.back => 8, MouseKey.forward => 9 }, down);

  double _dx = 0, _dy = 0;
  @override
  void wheel(double dx, double dy) {
    // X11 knows whole notches only.
    const notch = 50.0;
    _dx += dx;
    _dy += dy;
    void turn(int b) {
      _click(b, true);
      _click(b, false);
    }

    for (; _dy >= notch; _dy -= notch) {
      turn(5);
    }
    for (; _dy <= -notch; _dy += notch) {
      turn(4);
    }
    for (; _dx >= notch; _dx -= notch) {
      turn(7);
    }
    for (; _dx <= -notch; _dx += notch) {
      turn(6);
    }
  }

  @override
  void key(int usage, bool down) {
    final c = LinuxInjector.codes[usage];
    if (c == null || c < 8 || c > 255) return;
    _key(_d, c, down ? 1 : 0, 0);
    _flush(_d);
  }

  /// Key codes that mean nothing on this keyboard, borrowed to type text.
  late final List<int> _spare = () {
    final a = calloc<Int32>(3);
    _range(_d, a, a + 1);
    final from = a[0], count = a[1] - a[0] + 1;
    final m = _map(_d, from, count, a + 2);
    final per = a[2];
    final out = [
      for (var i = count - 1; i >= 0; i--)
        if (Iterable<int>.generate(per).every((j) => (m + (i * per + j)).value == 0)) from + i,
    ];
    _free(m.cast());
    calloc.free(a);
    return out.take(16).toList();
  }();

  Future<void> _typing = Future.value();
  @override
  Future<void> text(String s) => _typing = _typing.then((_) => _type(s.runes.toList()));

  Future<void> _type(List<int> runes) async {
    if (_spare.isEmpty) return;
    final sym = calloc<UnsignedLong>(2);
    void assign(int code, int keysym) {
      // The same with and without Shift.
      sym[0] = sym[1] = keysym;
      _change(_d, code, 2, sym, 1);
    }

    for (var i = 0; i < runes.length; i += _spare.length) {
      final part = runes.skip(i).take(_spare.length).toList();
      for (final (j, r) in part.indexed) {
        assign(_spare[j], r == 10 ? 0xFF0D : (r >= 0x20 && r <= 0x7E) || (r >= 0xA0 && r <= 0xFF) ? r : 0x1000000 | r);
      }
      _sync(_d, 0);
      // Programs read the new meaning before the first press arrives.
      await Future<void>.delayed(const Duration(milliseconds: 40));
      for (var j = 0; j < part.length; j++) {
        _key(_d, _spare[j], 1, 0);
        _key(_d, _spare[j], 0, 0);
      }
      _sync(_d, 0);
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    for (final c in _spare) {
      assign(c, 0);
    }
    _sync(_d, 0);
    calloc.free(sym);
  }

  @override
  Future<void> lock() async {
    final r = await Process.run('loginctl', ['lock-session']);
    if (r.exitCode != 0) await Process.run('xdg-screensaver', ['lock']);
  }

  @override
  void dispose() {
    super.dispose();
    _close(_d);
  }
}
