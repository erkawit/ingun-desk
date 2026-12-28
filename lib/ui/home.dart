import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/client.dart';
import '../core/host.dart';
import '../core/session.dart';
import '../i18n.dart';
import '../state.dart';
import 'account.dart';
import 'knock.dart';
import 'settings.dart';
import 'start.dart';
import 'theme.dart';
import 'update.dart';
import 'viewer.dart';

/// The window: a column with the connections, and the start page or the
/// screen of another device beside it.
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final _drawer = GlobalKey<ScaffoldState>();
  late final StreamSubscription<String> _notices;

  /// What another device changed shows when the person comes back here.
  DateTime _synced = DateTime.now();
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed || DateTime.now().difference(_synced).inSeconds < 60) return;
    _synced = DateTime.now();
    unawaited(app.sync());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notices = app.notices.stream.listen((t) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(tr(t)), duration: const Duration(seconds: 6)));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notices.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UpdatePrompts(
        child: KnockPrompts(
          child: ListenableBuilder(
            listenable: app,
            builder: (context, _) => LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 860;
              final c = app.front;
              if (c != null && c.phase != Phase.waiting && !c.filesOnly) {
                // A screen needs all the room there is on small windows.
                return Scaffold(body: SafeArea(child: Viewer(c, key: ObjectKey(c), side: wide ? const Sidebar() : null)));
              }
              final page = c == null ? const StartPage() : Viewer(c, key: ObjectKey(c));
              return Scaffold(
                key: _drawer,
                drawer: wide ? null : Drawer(width: 280, child: SafeArea(child: Sidebar(onPick: () => _drawer.currentState?.closeDrawer()))),
                body: SafeArea(
                  child: Row(children: [
                    if (wide) const Sidebar(),
                    Expanded(
                      child: Column(children: [
                        if (!wide) _bar(context),
                        Expanded(child: page),
                      ]),
                    ),
                  ]),
                ),
              );
            }),
          ),
        ),
      );

  Widget _bar(BuildContext context) => SizedBox(
        height: 52,
        child: Row(children: [
          IconButton(tooltip: tr('menu'), onPressed: () => _drawer.currentState?.openDrawer(), icon: const Icon(Icons.menu)),
          Image.asset('assets/icon.png', width: 28, height: 28, filterQuality: FilterQuality.medium),
          const SizedBox(width: 10),
          const Expanded(child: Text('IngUn Desk', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
          const UpdateButton(),
          IconButton(tooltip: tr('settings'), onPressed: () => showSettings(context), icon: const Icon(Icons.settings_outlined)),
        ]),
      );
}

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, this.onPick});

  /// Closes the drawer after a choice.
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 232,
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
              child: Row(children: [
                Image.asset('assets/icon.png', width: 32, height: 32, filterQuality: FilterQuality.medium),
                const SizedBox(width: 10),
                const Expanded(child: Text('IngUn Desk', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                const UpdateButton(),
              ]),
            ),
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                SideRow(icon: Icons.home_outlined, label: tr('start'), selected: app.front == null, onTap: () => _go(null)),
                if (app.clients.isNotEmpty) _title(context, tr('sessions')),
                for (final c in app.clients) _client(context, c),
                if (app.hosts.any((h) => h.phase != Phase.waiting)) _title(context, tr('thisDevice')),
                for (final h in app.hosts)
                  if (h.phase != Phase.waiting) HostRow(h),
              ]),
            ),
            if (app.config.account != null || app.account != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: SideRow(
                    icon: app.account == null ? Icons.account_circle_outlined : Icons.account_circle,
                    label: app.account?.email ?? tr('a.enter'),
                    onTap: () {
                      onPick?.call();
                      unawaited(showAccount(context));
                    }),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
              child: SideRow(
                  icon: Icons.settings_outlined,
                  label: tr('settings'),
                  onTap: () {
                    onPick?.call();
                    showSettings(context);
                  }),
            ),
          ]),
        ),
      );

  void _go(ClientSession? c) {
    app.show(c);
    onPick?.call();
  }

  Widget _title(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
        child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );

  Widget _client(BuildContext context, ClientSession c) => SideRow(
        icon: c.filesOnly ? Icons.folder_copy_outlined : systemIcon(c.peerOs),
        label: c.peerId.isEmpty ? '…' : app.peerFor(c.peerId).label,
        selected: app.front == c,
        onTap: () => _go(c),
        trailing: IconButton(
          tooltip: tr('stop'),
          iconSize: 15,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          onPressed: () => unawaited(c.end('stopped')),
          icon: const Icon(Icons.close),
        ),
      );
}

/// Somebody who is connected to this device, with a way to end it.
class HostRow extends StatelessWidget {
  const HostRow(this.h, {super.key});
  final HostSession h;
  @override
  Widget build(BuildContext context) => SideRow(
        icon: h.filesOnly ? Icons.folder_copy_outlined : Icons.visibility_outlined,
        label: h.peerName,
        onTap: () => showHost(context, h),
        trailing: IconButton(
          tooltip: tr('stop'),
          iconSize: 15,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 28, height: 28),
          onPressed: () => unawaited(h.end('stopped')),
          icon: Icon(Icons.close, color: Theme.of(context).colorScheme.error),
        ),
      );
}

class SideRow extends StatelessWidget {
  const SideRow({super.key, required this.icon, required this.label, required this.onTap, this.selected = false, this.trailing});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? cs.primary.withValues(alpha: 0.13) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
              child: Row(children: [
                Icon(icon, size: 19, color: selected ? cs.primary : cs.onSurfaceVariant),
                const SizedBox(width: 11),
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: selected ? FontWeight.w600 : null))),
                ?trailing,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
