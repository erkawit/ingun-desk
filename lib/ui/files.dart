import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/client.dart';
import '../core/files.dart';
import '../core/link.dart';
import '../core/native.dart';
import '../i18n.dart';
import '../state.dart';
import 'format.dart';
import 'start.dart' show askText;
import 'theme.dart';

/// The files of both devices beside each other, with what is on its way below.
class FilesPage extends StatefulWidget {
  const FilesPage(this.c, {super.key, this.onClose});
  final ClientSession c;
  final VoidCallback? onClose;
  @override
  State<FilesPage> createState() => _FilesPageState();
}

/// One of the two lists.
class _Side {
  _Side(this.load, this.make);
  final Future<RemoteFolder> Function(String path) load;
  final Future<void> Function(String path, String name) make;
  RemoteFolder at = const RemoteFolder('', null, '/', []);
  String? error;
  bool busy = false;
  final picked = <String>{};
}

class _FilesPageState extends State<FilesPage> {
  ClientSession get c => widget.c;
  late final _here = _Side((path) async => RemoteFolder(path, parentOf(path), Platform.pathSeparator, await listFolder(path)), (path, name) => Directory(p.join(path, safePath(name))).create());
  late final _there = _Side(c.list, c.makeFolder);
  int _tab = 1;
  final _finished = <FileJob>{};

  @override
  void initState() {
    super.initState();
    c.addListener(_jobs);
    unawaited(_go(_here, ''));
    unawaited(_go(_there, ''));
  }

  @override
  void dispose() {
    c.removeListener(_jobs);
    super.dispose();
  }

  /// What has just arrived shows up in its list.
  void _jobs() {
    for (final j in c.jobs) {
      if (j.state != JobState.running && _finished.add(j)) {
        final s = j.sending ? _there : _here;
        unawaited(_go(s, s.at.path));
      }
    }
  }

  Future<void> _go(_Side s, String path) async {
    if (s == _here && Platform.isAndroid && !(await Native.call<bool>('hasStorage') ?? false)) Native.send('askStorage');
    if (!mounted) return;
    setState(() => s.busy = true);
    try {
      final f = await s.load(path);
      s
        ..at = f
        ..error = null
        ..picked.clear();
    } on LinkError catch (e) {
      s.error = tr(e.why);
    } on FileSystemException catch (e) {
      s.error = e.osError?.message ?? e.message;
    }
    if (mounted) setState(() => s.busy = false);
  }

  void _copy(_Side from) {
    final to = from == _here ? _there : _here;
    if (to.at.path.isEmpty) return app.say('pickFirst');
    final paths = from.picked.toList();
    from == _here ? c.upload(paths, to.at.path) : c.download(paths, to.at.path);
    setState(from.picked.clear);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final both = box.maxWidth >= 520;
        final cs = Theme.of(context).colorScheme;
        return ListenableBuilder(
          listenable: c,
          builder: (context, _) => Column(children: [
            SizedBox(
              height: 48,
              child: Row(children: [
                const SizedBox(width: 14),
                Expanded(child: Text('${tr('files')} · ${app.peerFor(c.peerId).label}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                if (widget.onClose != null)
                  IconButton(tooltip: tr('close'), onPressed: widget.onClose, icon: const Icon(Icons.close, size: 20))
                else
                  IconButton(tooltip: tr('stop'), onPressed: () => unawaited(c.end('stopped')), icon: Icon(Icons.close, size: 22, color: cs.error)),
                const SizedBox(width: 6),
              ]),
            ),
            if (!both)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [ButtonSegment(value: 0, label: Text(tr('here'))), ButtonSegment(value: 1, label: Text(tr('there')))],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: both
                    ? Row(children: [Expanded(child: _list(_here)), const SizedBox(width: 10), Expanded(child: _list(_there))])
                    : _list(_tab == 0 ? _here : _there),
              ),
            ),
            if (c.jobs.isNotEmpty) _transfers(cs),
          ]),
        );
      });

  Widget _list(_Side s) {
    final cs = Theme.of(context).colorScheme;
    final here = s == _here, f = s.at;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: cs.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        SizedBox(
          height: 44,
          child: Row(children: [
            IconButton(tooltip: tr('up'), onPressed: f.up == null ? null : () => _go(s, f.up!), icon: const Icon(Icons.arrow_upward, size: 19)),
            Expanded(
              child: Tooltip(
                message: f.path,
                child: Row(children: [
                  Icon(systemIcon(here ? systemName : c.peerOs), size: 17, color: cs.onSurfaceVariant),
                  const SizedBox(width: 7),
                  Expanded(child: Text(f.path.isEmpty ? tr(here ? 'here' : 'there') : _folderName(f.path), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                ]),
              ),
            ),
            if (f.path.isNotEmpty)
              IconButton(
                tooltip: tr('newFolder'),
                onPressed: () async {
                  final n = await askText(context, title: tr('newFolder'), hint: tr('folderName'));
                  if (n == null) return;
                  try {
                    await s.make(f.path, n);
                  } on LinkError catch (e) {
                    app.say(e.why);
                  } on FileSystemException catch (e) {
                    app.say(e.osError?.message ?? e.message);
                  } on FormatException {
                    app.say('name');
                  }
                  await _go(s, f.path);
                },
                icon: const Icon(Icons.create_new_folder_outlined, size: 19),
              ),
          ]),
        ),
        if (s.busy) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2, child: Divider()),
        Expanded(
          child: s.error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(s.error!, textAlign: TextAlign.center),
                      const SizedBox(height: 10),
                      TextButton(onPressed: () => _go(s, f.path), child: Text(tr('retry'))),
                    ]),
                  ),
                )
              : f.items.isEmpty && !s.busy
                  ? Center(child: Text(tr('emptyFolder'), style: TextStyle(color: cs.onSurfaceVariant)))
                  : ListView.builder(itemExtent: Platform.isAndroid ? 48 : 38, itemCount: f.items.length, itemBuilder: (_, i) => _row(s, f.items[i])),
        ),
        if (s.picked.isNotEmpty)
          Container(
            color: cs.primary.withValues(alpha: 0.1),
            padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
            child: Row(children: [
              Expanded(child: Text(tr('selected', ['${s.picked.length}']), style: const TextStyle(fontSize: 13))),
              FilledButton.icon(
                onPressed: () => _copy(s),
                icon: Icon(here ? Icons.arrow_forward : Icons.arrow_back, size: 17),
                label: Text(tr(here ? 'toThere' : 'toHere'), overflow: TextOverflow.ellipsis),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _row(_Side s, Item i) {
    final cs = Theme.of(context).colorScheme;
    final path = s.at.child(i), on = s.picked.contains(path);
    void pick() => setState(() => on ? s.picked.remove(path) : s.picked.add(path));
    return Material(
      color: on ? cs.primary.withValues(alpha: 0.14) : Colors.transparent,
      child: InkWell(
        onTap: i.isDir ? () => _go(s, path) : pick,
        onLongPress: s.at.path.isEmpty ? null : pick,
        child: Row(children: [
          // The first list holds places, which nobody means to copy whole.
          if (s.at.path.isEmpty) const SizedBox(width: 14) else Checkbox(value: on, onChanged: (_) => pick(), visualDensity: VisualDensity.compact),
          Icon(i.isDir ? Icons.folder_rounded : Icons.insert_drive_file_outlined, size: 20, color: i.isDir ? const Color(0xFFE5A93C) : cs.onSurfaceVariant),
          const SizedBox(width: 9),
          Expanded(child: Text(i.path == null ? i.name : tr(i.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5))),
          if (!i.isDir) Text(formatSize(i.size), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(width: 12),
        ]),
      ),
    );
  }

  Widget _transfers(ColorScheme cs) => Container(
        constraints: const BoxConstraints(maxHeight: 190),
        decoration: BoxDecoration(color: cs.surface, border: Border(top: BorderSide(color: cs.outlineVariant))),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(14, 8, 8, 8), children: [
          for (final j in c.jobs.reversed)
            SizedBox(
              height: 46,
              child: Row(children: [
                Icon(j.sending ? Icons.upload : Icons.download, size: 19, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(j.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                    if (j.state == JobState.running)
                      Padding(padding: const EdgeInsets.only(top: 5, right: 8), child: LinearProgressIndicator(value: j.part))
                    else
                      Text(
                        switch (j.state) { JobState.done => '${tr('job.done')} · ${formatSize(j.moved)}', JobState.failed => tr('job.failed', [tr(j.error ?? 'failed')]), _ => tr('job.cancelled') },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: j.state == JobState.failed ? cs.error : cs.onSurfaceVariant),
                      ),
                  ]),
                ),
                if (j.state == JobState.running) ...[
                  Text('${formatSize(j.speed)}/s', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  IconButton(tooltip: tr('cancel'), onPressed: () => c.stopJob(j), icon: const Icon(Icons.close, size: 18)),
                ],
              ]),
            ),
        ]),
      );
}

/// The last part of a path from any system, and the path itself for a drive.
String _folderName(String path) => path.split(RegExp(r'[/\\]')).lastWhere((x) => x.isNotEmpty, orElse: () => path);
