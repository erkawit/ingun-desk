import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart' hide showSearch;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/update.dart';
import '../i18n.dart';
import '../state.dart';
import '../updates.dart';
import 'format.dart';

bool _open = false;

/// The window about a new version: what it brings, its download, and the
/// question whether to install it.
Future<void> showUpdate(BuildContext context) async {
  if (_open || app.updates.news == null) return;
  _open = true;
  app.updates.seen();
  try {
    await showDialog<void>(context: context, builder: (_) => const _UpdateDialog());
  } finally {
    _open = false;
  }
}

/// Looks for new versions and shows them by itself, on top of [child].
class UpdatePrompts extends StatefulWidget {
  const UpdatePrompts({super.key, required this.child, this.quiet = false});
  final Widget child;

  /// The app was started to show a certain folder, so nothing gets in the way.
  final bool quiet;
  @override
  State<UpdatePrompts> createState() => _UpdatePromptsState();
}

class _UpdatePromptsState extends State<UpdatePrompts> with WidgetsBindingObserver {
  late final Timer _timer;
  DateTime? _away;
  Updates get _u => app.updates;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(hours: 1), (_) => unawaited(_look()));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_u.arrived != null) app.say(tr('u.arrived', ['${_u.arrived}']));
      unawaited(_look(opened: true));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _away = DateTime.now();
    if (s != AppLifecycleState.resumed || _away == null) return;
    // Phones keep apps in memory, so coming back after a while is opening it.
    final long = DateTime.now().difference(_away!).inMinutes >= 30;
    _away = null;
    if (long) unawaited(_look(opened: true));
  }

  Future<void> _look({bool opened = false}) async {
    if (!_u.supported) return;
    // Something even newer may be out; without a connection there is no wait.
    await _u.check(every: Duration(hours: opened ? 1 : 12)).timeout(const Duration(seconds: 6), onTimeout: () {});
    if (!mounted || widget.quiet || _u.downloading) return;
    if (_u.unseen || (opened && _u.isReady)) await showUpdate(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// In the toolbar while there is a new version, with its progress around it.
class UpdateButton extends StatelessWidget {
  const UpdateButton({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.updates,
        builder: (context, _) {
          final u = app.updates, n = u.news;
          if (n == null) return const SizedBox();
          final cs = Theme.of(context).colorScheme;
          final label = u.downloading ? '${tr('u.downloading', ['${n.version}'])}: ${_percent(u)}' : '${tr('u.button')}: ${n.version}';
          return IconButton(
            tooltip: label,
            onPressed: () => showUpdate(context),
            color: cs.primary,
            iconSize: 20,
            icon: Stack(alignment: Alignment.center, children: [
              Badge(isLabelVisible: !u.downloading, smallSize: 8, child: Icon(u.isReady ? Icons.download_done : Icons.system_update_alt)),
              if (u.downloading) SizedBox(width: 30, height: 30, child: CircularProgressIndicator(value: u.part, strokeWidth: 2.5)),
            ]),
          );
        },
      );
}

String _percent(Updates u) => '${(u.part * 100).floor()}%';

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog();
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  String? _problem;
  bool _starting = false;
  Updates get _u => app.updates;

  Future<void> _download() async {
    setState(() => _problem = null);
    final nav = Navigator.of(context, rootNavigator: true);
    // Done in the background, it asks again by itself.
    if (await _u.download() && !mounted && nav.mounted) unawaited(showUpdate(nav.context));
  }

  Future<void> _install() async {
    if (app.clients.isNotEmpty || app.hosts.isNotEmpty) return setState(() => _problem = tr('u.wait'));
    setState(() {
      _starting = true;
      _problem = null;
    });
    if (installWay == InstallWay.portable) {
      final to = (await getDownloadsDirectory())?.path;
      final at = to == null ? _u.readyPath : p.join(to, p.basename(_u.readyPath));
      try {
        if (to != null) await File(_u.readyPath).copy(at);
        await Process.start('explorer.exe', ['/select,', at]);
        if (mounted) Navigator.pop(context);
      } on FileSystemException catch (e) {
        if (mounted) setState(() => _problem = e.osError?.message ?? e.message);
      }
      if (mounted) setState(() => _starting = false);
      return;
    }
    await app.save();
    if (!mounted) return;
    final ok = await _u.install();
    // The installer replaces this copy, and then opens the new one.
    if (ok && !Platform.isAndroid) exit(0);
    if (!mounted) return;
    if (ok) return Navigator.pop(context);
    setState(() {
      _starting = false;
      _problem = _u.isReady ? tr('u.noStart') : null;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _u,
        builder: (context, _) {
          final n = _u.news;
          if (n == null) return const SizedBox();
          final cs = Theme.of(context).colorScheme;
          final soft = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
          final ready = _u.isReady, busy = _u.downloading;
          final problem = _problem ?? (_u.failed ? tr(_u.damaged ? 'u.damaged' : 'u.failed') : null);
          return AlertDialog(
            icon: Icon(ready ? Icons.task_alt : Icons.system_update_alt, size: 34, color: cs.primary),
            title: Text(tr(busy ? 'u.downloading' : ready ? 'u.ready' : 'u.found', ['${n.version}']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
            content: SizedBox(
              width: 460,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('u.yours', ['${_u.current}']), textAlign: TextAlign.center, style: soft),
                const SizedBox(height: 14),
                Text(tr('u.whatsNew'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(10), border: Border.all(color: cs.outlineVariant)),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(padding: const EdgeInsets.all(14), child: Notes(n.notes)),
                  ),
                ),
                const SizedBox(height: 14),
                if (busy) ...[
                  LinearProgressIndicator(value: _u.part, minHeight: 8, borderRadius: BorderRadius.circular(4)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text(_percent(_u), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: cs.primary)),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${formatSize(_u.bytes ?? 0)} / ${formatSize(n.size)}', textAlign: TextAlign.end, style: soft)),
                  ]),
                ] else if (problem != null)
                  Text(problem, style: TextStyle(color: cs.error))
                else if (ready) ...[
                  Text(tr('u.ask'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('${tr('u.${installWay == InstallWay.portable ? 'portable' : installWay == InstallWay.package ? 'package' : Platform.isAndroid ? 'android' : 'restarts'}')} ${tr('u.askHint')}', style: soft),
                ],
              ]),
            ),
            actionsOverflowButtonSpacing: 4,
            actions: busy
                ? [
                    TextButton(onPressed: _u.cancel, child: Text(tr('cancel'))),
                    FilledButton.tonal(onPressed: () => Navigator.pop(context), child: Text(tr('u.hide'))),
                  ]
                : [
                    TextButton(onPressed: _starting ? null : () => Navigator.pop(context), child: Text(tr('u.later'))),
                    if (ready)
                      FilledButton(onPressed: _starting ? null : _install, child: Text(installWay == InstallWay.portable ? tr('u.showFile') : tr('u.installNow')))
                    else
                      FilledButton(onPressed: _download, child: Text(_u.failed ? tr('retry') : tr('u.update', [formatSize(n.size)]))),
                  ],
          );
        },
      );
}

/// The few marks that the CHANGELOG uses: headings, points, bold and code.
class Notes extends StatelessWidget {
  const Notes(this.text, {super.key});
  final String text;

  static List<InlineSpan> _spans(String s) => [
        for (final m in RegExp(r'\*\*(.+?)\*\*|`(.+?)`|[^*`]+|[*`]').allMatches(s))
          TextSpan(text: m[1] ?? m[2] ?? m[0], style: m[1] == null ? null : const TextStyle(fontWeight: FontWeight.w600)),
      ];

  @override
  Widget build(BuildContext context) {
    final lines = [for (final l in text.split('\n')) if (l.trim().isNotEmpty) l];
    if (lines.isEmpty) return Text(tr('u.noNotes'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, l) in lines.indexed)
        if (l.startsWith('#'))
          Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 10, bottom: 6), child: Text(l.replaceFirst(RegExp('^#+ *'), ''), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)))
        else if (RegExp(r'^( *)[-*] (.*)$').firstMatch(l) case final m?)
          Padding(
            padding: EdgeInsets.only(left: m[1]!.isEmpty ? 0 : 16, bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('•  '),
              Expanded(child: Text.rich(TextSpan(children: _spans(m[2]!)))),
            ]),
          )
        else
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Text.rich(TextSpan(children: _spans(l)))),
    ]);
  }
}

/// The lines about new versions in the settings.
class UpdateSettings extends StatelessWidget {
  const UpdateSettings({super.key});

  Future<void> _check(BuildContext context) async {
    await app.updates.check();
    if (context.mounted && app.updates.news != null && !app.updates.failed) await showUpdate(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.updates,
        builder: (context, _) {
          final u = app.updates;
          if (!u.supported) return const SizedBox();
          final state = u.checking
              ? tr('u.checking')
              : u.downloading
                  ? '${tr('u.downloading', ['${u.found!.version}'])}: ${_percent(u)}'
                  : u.failed && u.news == null
                      ? tr('u.checkFailed')
                      : u.news != null
                          ? tr(u.isReady ? 'u.ready' : 'u.found', ['${u.news!.version}'])
                          : u.checkedNow
                              ? tr('u.latest')
                              : null;
          return Column(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.system_update_alt),
              title: Text(tr('u.check')),
              subtitle: state == null ? null : Text(state),
              onTap: u.checking ? null : () => u.downloading ? showUpdate(context) : _check(context),
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('u.auto')), subtitle: Text(tr('u.autoHint')), value: u.auto, onChanged: u.setAuto),
          ]);
        },
      );
}
