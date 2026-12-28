import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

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
