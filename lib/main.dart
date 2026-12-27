import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'check.dart';
import 'core/native.dart';
import 'desktop.dart';
import 'setup/install.dart';
import 'setup/setup_page.dart';
import 'state.dart';
import 'ui/frame.dart';
import 'ui/home.dart';
import 'version.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  Native.init();
  if (args.contains('--autostart=on')) exit(Desktop.setAutostart(true) ? 0 : 1);
  if (args.contains('--setup') || isSetupCopy) return runSetup(args);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Anuphan'], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await AppState.load();
  final hidden = args.contains('--hidden');
  if (isDesktop && !await isOnlyCopy(app.dataDir, quiet: hidden, onAgain: () => Desktop.instance?.show())) exit(0);
  await app.updates.start(app.dataDir, appBuild, () => app.lang);
  runApp(const IngUnApp());
  if (isDesktop) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Desktop.start(hidden: hidden);
      app.onKnock = (_) => Desktop.instance?.show();
    });
  } else {
    app.onKnock = (h) => Native.send('knock', {'name': h.peerName});
  }
  unawaited(app.startServices());
  final check = args.where((a) => a.startsWith('--check=')).firstOrNull;
  if (check != null) unawaited(runCheck(check.substring(8)));
  if (args.any((a) => a.startsWith('--reach='))) unawaited(runReach(args));
}

class IngUnApp extends StatelessWidget {
  const IngUnApp({super.key});
  @override
  Widget build(BuildContext context) => const AppFrame(home: HomePage());
}
