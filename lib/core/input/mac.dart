import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart' show kMacOsToPhysicalKey;

import 'injector.dart';

final class _Point extends Struct {
  @Double()
  external double x;
  @Double()
  external double y;
}

final class _Rect extends Struct {
  external _Point origin;
  external _Point size;
}

/// Mac: Quartz events. macOS asks the person once, under Accessibility.
class MacInjector extends Injector {
  static final _cg = DynamicLibrary.open('/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices');
  static final _list = _cg.lookupFunction<Int32 Function(Uint32, Pointer<Uint32>, Pointer<Uint32>), int Function(int, Pointer<Uint32>, Pointer<Uint32>)>('CGGetActiveDisplayList');
  static final _bounds = _cg.lookupFunction<_Rect Function(Uint32), _Rect Function(int)>('CGDisplayBounds');
  static final _main = _cg.lookupFunction<Uint32 Function(), int Function()>('CGMainDisplayID');
  static final _mouse = _cg.lookupFunction<Pointer<Void> Function(Pointer<Void>, Uint32, _Point, Uint32), Pointer<Void> Function(Pointer<Void>, int, _Point, int)>('CGEventCreateMouseEvent');
  static final _keyboard = _cg.lookupFunction<Pointer<Void> Function(Pointer<Void>, Uint16, Bool), Pointer<Void> Function(Pointer<Void>, int, bool)>('CGEventCreateKeyboardEvent');
  // The version without variable arguments, which Dart calls the same way on
  // both kinds of processor.
  static final _wheel = _cg.lookupFunction<Pointer<Void> Function(Pointer<Void>, Uint32, Uint32, Int32, Int32, Int32), Pointer<Void> Function(Pointer<Void>, int, int, int, int, int)>('CGEventCreateScrollWheelEvent2');
  static final _setInt = _cg.lookupFunction<Void Function(Pointer<Void>, Uint32, Int64), void Function(Pointer<Void>, int, int)>('CGEventSetIntegerValueField');
  static final _setFlags = _cg.lookupFunction<Void Function(Pointer<Void>, Uint64), void Function(Pointer<Void>, int)>('CGEventSetFlags');
  static final _setText = _cg.lookupFunction<Void Function(Pointer<Void>, UnsignedLong, Pointer<Uint16>), void Function(Pointer<Void>, int, Pointer<Uint16>)>('CGEventKeyboardSetUnicodeString');
  static final _post = _cg.lookupFunction<Void Function(Uint32, Pointer<Void>), void Function(int, Pointer<Void>)>('CGEventPost');
  static final _release = _cg.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('CFRelease');
  static final _trusted = _cg.lookupFunction<Bool Function(), bool Function()>('AXIsProcessTrusted');
  static final _seesScreen = _cg.lookupFunction<Bool Function(), bool Function()>('CGPreflightScreenCaptureAccess');
  static final _askScreen = _cg.lookupFunction<Bool Function(), bool Function()>('CGRequestScreenCaptureAccess');
  static final _codes = reversed(kMacOsToPhysicalKey);

  /// Whether macOS lets this app see the screen; [ask] makes it ask.
  static bool canSee({bool ask = false}) => _seesScreen() || (ask && _askScreen());

  @override
  Future<bool> get allowed async => _trusted();
  @override
  Future<void> ask() async => Process.run('/usr/bin/open', ['x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility']);

  @override
  List<ScreenInfo> screens() {
    final ids = calloc<Uint32>(16), n = calloc<Uint32>();
    try {
      if (_list(16, ids, n) != 0) return const [];
      final main = _main();
      return [
        for (var i = 0; i < n.value; i++)
          if (_bounds(ids[i]) case final b) ScreenInfo('${ids[i]}', '${i + 1}', b.origin.x, b.origin.y, b.size.x, b.size.y, primary: ids[i] == main),
      ];
    } finally {
      calloc.free(ids);
      calloc.free(n);
    }
  }

  void _send(Pointer<Void> e) {
    if (e == nullptr) return;
    _setFlags(e, _flags);
    _post(0, e);
    _release(e);
  }

  /// Which modifier keys are held; events do not know it by themselves.
  int get _flags {
    var f = 0;
    if (holds(0x700e1) || holds(0x700e5)) f |= 0x20000;
    if (holds(0x700e0) || holds(0x700e4)) f |= 0x40000;
    if (holds(0x700e2) || holds(0x700e6)) f |= 0x80000;
    if (holds(0x700e3) || holds(0x700e7)) f |= 0x100000;
    return f;
  }

  _Point get _here {
    final s = screen;
    final (x, y) = at;
    return Struct.create<_Point>()
      ..x = (s?.x ?? 0) + x * ((s?.width ?? 1) - 1)
      ..y = (s?.y ?? 0) + y * ((s?.height ?? 1) - 1);
  }

  MouseKey? _down;
  int _clicks = 0;
  DateTime _last = DateTime(2000);
  (double, double) _where = (0, 0);

  @override
  void move(double x, double y) => _send(switch (_down) {
        MouseKey.left => _mouse(nullptr, 6, _here, 0),
        MouseKey.right => _mouse(nullptr, 7, _here, 1),
        null => _mouse(nullptr, 5, _here, 0),
        final k => _mouse(nullptr, 27, _here, _number(k)),
      });

  static int _number(MouseKey k) => switch (k) { MouseKey.left => 0, MouseKey.right => 1, MouseKey.middle => 2, MouseKey.back => 3, MouseKey.forward => 4 };

  @override
  void button(MouseKey k, bool down) {
    if (down) {
      final now = DateTime.now(), p = _here;
      final (x, y) = _where;
      final near = (p.x - x).abs() < 5 && (p.y - y).abs() < 5;
      _clicks = near && now.difference(_last).inMilliseconds < 500 ? _clicks + 1 : 1;
      _last = now;
      _where = (p.x, p.y);
    }
    _down = down ? k : null;
    final kind = switch (k) { MouseKey.left => down ? 1 : 2, MouseKey.right => down ? 3 : 4, _ => down ? 25 : 26 };
    final e = _mouse(nullptr, kind, _here, _number(k));
    // Without a click count there are no double-clicks.
    if (e != nullptr) _setInt(e, 1, _clicks);
    _send(e);
  }

  @override
  void wheel(double dx, double dy) => _send(_wheel(nullptr, 0, 2, -dy.round(), -dx.round(), 0));

  @override
  void key(int usage, bool down) {
    final c = _codes[usage];
    if (c != null) _send(_keyboard(nullptr, c, down));
  }

  @override
  Future<void> text(String s) async {
    // Whole characters; macOS takes up to 20 units at once.
    final u = calloc<Uint16>(2);
    for (final r in s.runes) {
      if (r == 10) {
        key(0x70028, true);
        key(0x70028, false);
        continue;
      }
      final units = String.fromCharCode(r).codeUnits;
      for (var i = 0; i < units.length; i++) {
        u[i] = units[i];
      }
      for (final down in [true, false]) {
        final e = _keyboard(nullptr, 0, down);
        if (e == nullptr) continue;
        _setText(e, units.length, u);
        _post(0, e);
        _release(e);
      }
    }
    calloc.free(u);
  }

  @override
  Future<void> lock() async {
    // Control, Command and Q.
    for (final down in [true, false]) {
      for (final k in down ? [0x700e0, 0x700e3, 0x70014] : [0x70014, 0x700e3, 0x700e0]) {
        onKey(k, down);
      }
    }
  }
}
