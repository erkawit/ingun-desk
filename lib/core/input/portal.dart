import 'dart:io';

import '../native.dart';
import 'injector.dart';
import 'linux.dart';

/// Wayland: org.freedesktop.portal.RemoteDesktop, spoken by the runner
/// (linux/runner/portal.cc). The desktop asks the person once.
class PortalInjector extends Injector {
  bool _started = false;

  @override
  Future<bool> get allowed async => _started = await Native.call<bool>('portalReady') ?? false;
  @override
  Future<void> ask() async => _started = await Native.call<bool>('portalStart') ?? false;

  // The desktop's own window lets the person choose what to share, so there
  // is one screen as far as this app knows.
  @override
  List<ScreenInfo> screens() => const [ScreenInfo('0', 'Wayland', 0, 0, 1, 1, primary: true)];

  void _do(String what, Map<String, Object?> a) {
    if (_started) Native.send(what, a);
  }

  @override
  void move(double x, double y) => _do('portalMove', {'x': x, 'y': y});
  @override
  void button(MouseKey k, bool down) => _do('portalButton', {
        // Linux' own numbers for the buttons of a mouse.
        'b': switch (k) { MouseKey.left => 0x110, MouseKey.right => 0x111, MouseKey.middle => 0x112, MouseKey.back => 0x113, MouseKey.forward => 0x114 },
        'd': down,
      });
  @override
  void wheel(double dx, double dy) => _do('portalWheel', {'x': dx, 'y': dy});
  @override
  void key(int usage, bool down) {
    final c = LinuxInjector.codes[usage];
    if (c != null) _do('portalKey', {'c': c - 8, 'd': down});
  }

  @override
  Future<void> text(String s) async {
    for (final r in s.runes) {
      final sym = r == 10 ? 0xFF0D : (r >= 0x20 && r <= 0x7E) || (r >= 0xA0 && r <= 0xFF) ? r : 0x1000000 | r;
      _do('portalSym', {'s': sym, 'd': true});
      _do('portalSym', {'s': sym, 'd': false});
    }
  }

  @override
  Future<void> lock() async => Process.run('loginctl', ['lock-session']);
}
