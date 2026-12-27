import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show Size;
import 'package:nativeapi/nativeapi.dart' show FileDialog, FileDialogMode, LaunchAtLogin;
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'i18n.dart';
import 'state.dart';

final bool isDesktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// The window, the icon in the system tray, and starting with the computer.
class Desktop {
  Desktop._(this.window);
  static Desktop? instance;
  final Window window;
  TrayIcon? _tray;
  MenuItem? _open, _quit;
  bool _leaving = false;

  /// [hidden]: started with the computer, so only the tray shows it.
  static void start({required bool hidden}) {
    final w = WindowManager.instance.getCurrent() ?? WindowManager.instance.getAll().firstOrNull;
    if (w == null) return;
    final d = instance = Desktop._(w);
    w.title = 'IngUn Desk';
    // On Linux the runner sets it, before the window shows.
    if (!Platform.isLinux) w.minimumSize = const Size(380, 480).toNative();
    d._icon();
    w.addListener((e) {
      if (e is! WindowCloseRequestedEvent || d._leaving) return;
      if (app.stay && d._tray != null) {
        e.request.cancel();
        w.hide();
      } else {
        e.request.cancel();
        unawaited(d.quit());
      }
    });
    // The runner does not show it (--hidden), and without a tray nothing else would.
    if (hidden && d._tray == null) w.show();
    app.addListener(d._words);
  }

  void _icon() {
    try {
      final t = TrayIcon.create();
      if (t == null) return;
      t.icon = ImageAsset.fromAsset('assets/tray.png');
      t.setTooltip('IngUn Desk');
      final m = Menu.create()!;
      _open = MenuItem.createWithLabelAndType(tr('t.open'), MenuItemType.normal)
        ?..addListener((e) {
          if (e is MenuItemClickedEvent) show();
        });
      _quit = MenuItem.createWithLabelAndType(tr('t.quit'), MenuItemType.normal)
        ?..addListener((e) {
          if (e is MenuItemClickedEvent) unawaited(quit());
        });
      m
        ..addItem(_open!)
        ..addSeparator()
        ..addItem(_quit!);
      t
        ..setContextMenu(m)
        ..setContextMenuTrigger(ContextMenuTrigger.rightClicked)
        ..addListener((e) {
          if (e is TrayIconClickedEvent) show();
        })
        ..setVisible(true);
      _tray = t;
    } catch (e) {
      // Some Linux desktops have no tray; closing the window then quits.
      debugPrint('tray: $e');
    }
  }

  String _shown = '';
  void _words() {
    final who = app.hosts.map((h) => h.peerName).join(', ');
    final text = who.isEmpty ? 'IngUn Desk' : tr('watching', [who]);
    if (_shown == '${app.lang}$text') return;
    _shown = '${app.lang}$text';
    _tray?.setTooltip(text);
    _open?.label = tr('t.open');
    _quit?.label = tr('t.quit');
  }

  void show() {
    window
      ..show()
      ..focus();
  }

  bool get full => window.isFullScreen;
  set full(bool v) => window.isFullScreen = v;

  Future<void> quit() async {
    _leaving = true;
    await app.shutDown();
    exit(0);
  }

  // ---- The window of the installer

  static Window? _setup;
  static void setupWindow(Size s) {
    final w = _setup = WindowManager.instance.getCurrent() ?? WindowManager.instance.getAll().firstOrNull;
    // On a Mac, the runner has made it so before it appeared.
    if (w == null || Platform.isMacOS) return;
    w
      ..title = 'IngUn Desk'
      ..titleBarStyle = TitleBarStyle.hidden
      ..setSize(s.toNative(), false)
      ..isResizable = false
      ..isMaximizable = false
      ..center();
  }

  static void drag() => _setup?.startDragging();
  static void minimize() => _setup?.minimize();
  static Future<String?> pickFolder(String start) async {
    final d = FileDialog.create(FileDialogMode.selectFolder);
    if (d == null) return null;
    final done = Completer<String?>();
    d.openAsync((ok) => done.complete(ok ? d.paths.firstOrNull : null));
    return done.future;
  }

  // ---- Starting with the computer

  static LaunchAtLogin? _login() => LaunchAtLogin.isSupported() ? LaunchAtLogin.createWithIdAndDisplayName('com.ingun.desk', 'IngUn Desk') : null;
  static bool get autostart {
    try {
      return _login()?.isEnabled ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool setAutostart(bool on) {
    try {
      final l = _login();
      if (l == null) return false;
      if (!on) return l.disable();
      l.setProgram(Platform.resolvedExecutable, const ['--hidden']);
      return l.enable();
    } catch (e) {
      debugPrint('autostart: $e');
      return false;
    }
  }
}

/// Only one copy runs, or two would take each other's calls. A second start
/// shows the window of the first. Returns false in the second copy.
Future<bool> isOnlyCopy(String dataDir, {required bool quiet, required void Function() onAgain}) async {
  final f = File(p.join(dataDir, 'running.json'));
  try {
    final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    final s = await Socket.connect('127.0.0.1', j['port'] as int, timeout: const Duration(seconds: 1));
    s.write('${j['key']} ${quiet ? 'quiet' : 'show'}\n');
    await s.flush();
    final a = await utf8.decodeStream(s).timeout(const Duration(seconds: 2));
    s.destroy();
    if (a.startsWith('here')) return false;
  } catch (_) {
    // Nobody there: the first copy, or one that ended badly.
  }
  final key = '${Random.secure().nextInt(1 << 32)}${Random.secure().nextInt(1 << 32)}';
  final server = await ServerSocket.bind('127.0.0.1', 0);
  server.listen((s) async {
    try {
      final l = await utf8.decoder.bind(s).transform(const LineSplitter()).first.timeout(const Duration(seconds: 2));
      if (!l.startsWith('$key ')) return s.destroy();
      if (l.endsWith('show')) onAgain();
      s.write('here');
      await s.flush();
      await s.close();
    } catch (_) {
      s.destroy();
    }
  });
  await Directory(dataDir).create(recursive: true);
  await f.writeAsString(jsonEncode({'port': server.port, 'key': key}));
  return true;
}
