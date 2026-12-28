import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../native.dart';
import 'linux.dart';
import 'mac.dart';
import 'windows.dart';

/// A monitor of this device. [id] is what the screen capture calls it.
class ScreenInfo {
  const ScreenInfo(this.id, this.name, this.x, this.y, this.width, this.height, {this.primary = false});
  final String id, name;

  /// In the units in which this system places the mouse.
  final double x, y, width, height;
  final bool primary;
}

enum MouseKey { left, right, middle, back, forward }

/// Moves the mouse and presses the keys of this device for somebody else.
abstract class Injector {
  /// Null where this system offers no way.
  static Injector? create() {
    try {
      if (Platform.isWindows) return WindowsInjector();
      if (Platform.isMacOS) return MacInjector();
      if (Platform.isLinux) return LinuxInjector.open();
      if (Platform.isAndroid) return AndroidInjector();
    } catch (_) {
      // Shown as "view only".
    }
    return null;
  }

  /// The system lets this app control it.
  Future<bool> get allowed async => true;

  /// Leads the person to where they allow it.
  Future<void> ask() async {}

  List<ScreenInfo> screens();

  /// Positions from here on are on this monitor.
  ScreenInfo? screen;

  /// [x] and [y] run from 0 to 1 over [screen].
  void move(double x, double y);
  void button(MouseKey k, bool down);

  /// In pixels; down and right are positive.
  void wheel(double dx, double dy);

  /// [usage] is the USB code of a key, the same on every system.
  void key(int usage, bool down);

  /// Types text that has no key, such as from a phone's keyboard.
  Future<void> text(String s);
  Future<void> lock();

  final _keys = <int>{};
  final _buttons = <MouseKey>{};
  double _x = 0, _y = 0;
  bool get anyButton => _buttons.isNotEmpty;

  /// Remembers what is held, so that nothing stays pressed when the
  /// connection breaks.
  void onMove(double x, double y) => move(_x = x.clamp(0, 1), _y = y.clamp(0, 1));
  void onButton(MouseKey k, bool down) {
    if (down ? !_buttons.add(k) : !_buttons.remove(k)) return;
    button(k, down);
  }

  void onKey(int usage, bool down) {
    // Repeats come as further presses.
    if (down) {
      _keys.add(usage);
    } else if (!_keys.remove(usage)) {
      return;
    }
    key(usage, down);
  }

  (double, double) get at => (_x, _y);
  bool holds(int usage) => _keys.contains(usage);

  void releaseAll() {
    for (final k in _keys.toList()) {
      onKey(k, false);
    }
    for (final b in _buttons.toList()) {
      onButton(b, false);
    }
  }

  void dispose() => releaseAll();
}

/// The system's code for each USB key code.
Map<int, int> reversed(Map<int, PhysicalKeyboardKey> m) => {for (final MapEntry(:key, :value) in m.entries) value.usbHidUsage: key};

/// Android: gestures and buttons of the accessibility service.
class AndroidInjector extends Injector {
  @override
  Future<bool> get allowed async => await Native.call<bool>('canControl') ?? false;
  @override
  Future<void> ask() => Native.call<void>('askControl');

  ScreenInfo _full = const ScreenInfo('0', 'Android', 0, 0, 1, 1, primary: true);
  @override
  List<ScreenInfo> screens() => [_full];

  /// The real size, which changes when the phone is turned.
  Future<void> measure() async {
    final m = await Native.call<Map<Object?, Object?>>('screen');
    if (m != null) _full = ScreenInfo('0', 'Android', 0, 0, (m['w'] as int).toDouble(), (m['h'] as int).toDouble(), primary: true);
  }

  @override
  void move(double x, double y) {
    if (_buttons.contains(MouseKey.left)) Native.send('touchMove', {'x': x, 'y': y});
  }

  @override
  void button(MouseKey k, bool down) {
    final (x, y) = at;
    if (k == MouseKey.left) return Native.send(down ? 'touchDown' : 'touchUp', {'x': x, 'y': y});
    if (!down) return;
    // The mouse buttons that a phone does not have, as other tools use them.
    Native.send('global', {'what': k == MouseKey.middle ? 'home' : 'back'});
  }

  @override
  void wheel(double dx, double dy) {
    final (x, y) = at;
    Native.send('scroll', {'x': x, 'y': y, 'dx': dx, 'dy': dy});
  }

  @override
  void key(int usage, bool down) {
    if (!down) return;
    final what = switch (usage) {
      0x70029 => 'back', // Escape
      0x7002a => 'erase', // Backspace
      0x7004c => 'delete',
      0x70028 || 0x70058 => 'enter',
      0x7004a => 'home',
      0x70050 => 'left',
      0x7004f => 'right',
      _ => null,
    };
    if (what != null) return Native.send('global', {'what': what});
    final ctrl = [0x700e0, 0x700e4, 0x700e3, 0x700e7].any(holds);
    if (ctrl) {
      final edit = switch (usage) { 0x70004 => 'selectAll', 0x70006 => 'copy', 0x70019 => 'paste', 0x7001b => 'cut', _ => null };
      if (edit != null) Native.send('global', {'what': edit});
    }
  }

  @override
  Future<void> text(String s) => Native.call<void>('type', {'text': s});
  @override
  Future<void> lock() => Native.call<void>('global', {'what': 'lock'});
}
