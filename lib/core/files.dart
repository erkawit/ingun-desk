import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// A file or folder in a list.
class Item {
  const Item(this.name, this.isDir, this.size, this.modified, [this.path]);
  final String name;
  final bool isDir;
  final int size, modified;

  /// Only for places, whose name is not their path.
  final String? path;

  List<Object?> toJson() => [name, isDir ? 1 : 0, size, modified, path];
  static Item? of(Object? j) => j is List && j.length >= 4 && j[0] is String && j[2] is int && j[3] is int ? Item(j[0] as String, j[1] == 1, j[2] as int, j[3] as int, j.length > 4 ? j[4] as String? : null) : null;
}

/// Folders to start from. An empty path stands for this list.
Future<List<Item>> places() async {
  final out = <Item>[];
  void add(String name, String path) {
    if (Directory(path).existsSync()) out.add(Item(name, true, 0, 0, path));
  }

  if (Platform.isAndroid) {
    const root = '/storage/emulated/0';
    add('Internal storage', root);
    for (final d in ['Download', 'DCIM', 'Pictures', 'Documents', 'Movies', 'Music']) {
      add(d, '$root/$d');
    }
    return out;
  }
  final home = Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '/';
  add('Home', home);
  for (final d in ['Desktop', 'Downloads', 'Documents', 'Pictures']) {
    add(d, p.join(home, d));
  }
  if (Platform.isWindows) {
    for (var c = 65; c <= 90; c++) {
      final d = '${String.fromCharCode(c)}:\\';
      add(d, d);
    }
  } else {
    add('/', '/');
    if (Platform.isMacOS) add('Volumes', '/Volumes');
  }
  return out;
}

/// The app's own settings, with saved passwords in them.
String? privateFolder;

/// Whether [path] is none of the business of whoever is connected, however it
/// is written.
Future<bool> isPrivate(String path) async {
  if (path.isEmpty) return false;
  try {
    path = await Directory(path).resolveSymbolicLinks();
  } on FileSystemException {
    path = p.normalize(p.absolute(path));
  }
  final own = privateFolder;
  if (own == null || !await Directory(own).exists()) return false;
  for (var at = path;; at = p.dirname(at)) {
    try {
      if (await FileSystemEntity.identical(at, own)) return true;
    } on FileSystemException {
      // Not there, or locked.
    }
    if (p.dirname(at) == at) return false;
  }
}

/// What is in [path], folders first.
Future<List<Item>> listFolder(String path) async {
  if (path.isEmpty) return places();
  final out = <Item>[];
  await for (final e in Directory(path).list(followLinks: false)) {
    try {
      final s = await e.stat();
      if (s.type == FileSystemEntityType.notFound) continue;
      out.add(Item(p.basename(e.path), s.type == FileSystemEntityType.directory, s.size, s.modified.millisecondsSinceEpoch));
    } on FileSystemException {
      // Locked by the system.
    }
    if (out.length >= 20000) break;
  }
  return out..sort((a, b) => a.isDir == b.isDir ? a.name.toLowerCase().compareTo(b.name.toLowerCase()) : (a.isDir ? -1 : 1));
}

String? parentOf(String path) {
  if (path.isEmpty) return null;
  final up = p.dirname(path);
  return up == path ? '' : up;
}

/// The other side names files with this. Nothing in it can lead out of the
/// chosen folder, whatever system made it.
String safePath(String remote) {
  final parts = [
    for (final s in remote.split(RegExp(r'[/\\]')))
      if (s.isNotEmpty && s != '.' && s != '..') _safeName(s),
  ];
  if (parts.isEmpty) throw const FormatException('No name');
  return p.joinAll(parts);
}

String _safeName(String s) {
  var n = s.replaceAll(RegExp(r'[\x00-\x1f]'), '_');
  if (Platform.isWindows || Platform.isAndroid) n = n.replaceAll(RegExp(r'[<>:"|?*]'), '_');
  if (Platform.isWindows) {
    n = n.replaceAll(RegExp(r'[. ]+$'), '_');
    if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)', caseSensitive: false).hasMatch(n)) n = '_$n';
  }
  return n;
}

/// "a.txt" becomes "a (2).txt" where the name is taken.
String freeName(String path) {
  var to = path;
  for (var i = 2; FileSystemEntity.typeSync(to, followLinks: false) != FileSystemEntityType.notFound; i++) {
    to = p.join(p.dirname(path), '${p.basenameWithoutExtension(path)} ($i)${p.extension(path)}');
  }
  return to;
}

/// The kinds of messages on the file channel. Each starts with its kind and
/// the number of the job.
abstract final class Frame {
  static const start = 0, file = 1, data = 2, end = 3, done = 4, failed = 5;
  static Uint8List of(int kind, int job, [List<int> body = const []]) {
    final b = Uint8List(5 + body.length);
    b[0] = kind;
    b.buffer.asByteData().setUint32(1, job);
    b.setRange(5, b.length, body);
    return b;
  }

  static Uint8List json(int kind, int job, Object body) => of(kind, job, utf8.encode(jsonEncode(body)));
}

enum JobState { running, done, failed, cancelled }

/// One transfer, in either direction.
abstract class FileJob {
  FileJob(this.id, this.name, this.changed);
  final int id;
  final String name;
  final void Function() changed;
  int files = 0, total = 0, moved = 0;
  String current = '';
  String? error;
  JobState state = JobState.running;
  bool get sending;
  double get part => total == 0 ? (state == JobState.done ? 1 : 0) : (moved / total).clamp(0, 1).toDouble();
  final _clock = Stopwatch()..start();
  int get speed => _clock.elapsedMilliseconds < 200 ? 0 : moved * 1000 ~/ _clock.elapsedMilliseconds;

  void finish(JobState s, [String? why]) {
    if (state != JobState.running) return;
    state = s;
    error = why;
    _clock.stop();
    changed();
  }

  void cancel() => finish(JobState.cancelled);
}

/// Sends files and folders over the file channel.
class SendJob extends FileJob {
  SendJob(super.id, super.name, super.changed, this.paths, this._put, this._room);
  final List<String> paths;
  final Future<void> Function(Uint8List) _put;

  /// Waits until the channel can take more.
  final Future<void> Function() _room;
  static const chunk = 60 * 1024, window = 24 << 20;
  int _acked = 0;
  Completer<void>? _wait;
  @override
  bool get sending => true;

  void ack(int bytes) {
    _acked = bytes;
    _wait?.complete();
    _wait = null;
  }

  @override
  void finish(JobState s, [String? why]) {
    super.finish(s, why);
    _wait?.complete();
    _wait = null;
  }

  Future<void> run() async {
    try {
      final all = <(String, String, bool, int)>[];
      for (final root in paths) {
        final base = p.dirname(root);
        final type = await FileSystemEntity.type(root);
        if (type == FileSystemEntityType.notFound) throw FileSystemException('Not found', root);
        if (await isPrivate(root)) throw FileSystemException('Not allowed', root);
        if (type == FileSystemEntityType.file) {
          all.add((root, p.basename(root), false, await File(root).length()));
          continue;
        }
        all.add((root, p.basename(root), true, 0));
        final private = <String, bool>{};
        await for (final e in Directory(root).list(recursive: true, followLinks: false)) {
          final folder = e is Directory ? e.path : p.dirname(e.path);
          if (private[folder] ??= await isPrivate(folder)) continue;
          final rel = p.split(p.relative(e.path, from: base)).join('/');
          if (e is Directory) all.add((e.path, rel, true, 0));
          if (e is File) all.add((e.path, rel, false, await e.length()));
          if (state != JobState.running) return;
        }
      }
      files = all.where((f) => !f.$3).length;
      total = all.fold(0, (n, f) => n + f.$4);
      await _put(Frame.json(Frame.start, id, {'files': files, 'bytes': total}));
      for (final (path, rel, dir, size) in all) {
        if (state != JobState.running) return;
        current = rel;
        await _put(Frame.json(Frame.file, id, {'p': rel, 'd': dir, 's': size}));
        if (dir) continue;
        final f = await File(path).open();
        try {
          for (;;) {
            while (moved - _acked > window && state == JobState.running) {
              await (_wait ??= Completer<void>()).future;
            }
            if (state != JobState.running) return;
            final b = await f.read(chunk);
            if (b.isEmpty) break;
            await _room();
            await _put(Frame.of(Frame.data, id, b));
            moved += b.length;
            changed();
          }
        } finally {
          await f.close();
        }
        await _put(Frame.of(Frame.end, id));
      }
      await _put(Frame.of(Frame.done, id));
      finish(JobState.done);
    } catch (e) {
      final why = e is FileSystemException ? (e.osError?.message ?? e.message) : '$e';
      if (state == JobState.running) {
        try {
          await _put(Frame.json(Frame.failed, id, {'why': why}));
        } catch (_) {
          // The connection is gone, too.
        }
      }
      finish(JobState.failed, why);
    }
  }
}

/// Takes files from the file channel into [folder].
class TakeJob extends FileJob {
  TakeJob(super.id, super.name, super.changed, this.folder, this._ack);
  final String folder;
  final void Function(int bytes) _ack;
  Future<void> _queue = Future.value();
  RandomAccessFile? _open;
  String? _part, _to;
  int _told = 0;

  /// The first folder or file in a transfer may have to get another name;
  /// everything inside follows it.
  final _roots = <String, String>{};
  @override
  bool get sending => false;

  void frame(Uint8List b) => _queue = _queue.then((_) async {
        if (state != JobState.running) return;
        try {
          await _take(b[0], Uint8List.sublistView(b, 5));
        } catch (e) {
          await _drop();
          finish(JobState.failed, e is FileSystemException ? (e.osError?.message ?? e.message) : '$e');
          _ack(-1);
        }
      });

  Future<void> _take(int kind, Uint8List body) async {
    Map<String, dynamic> json() => jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
    switch (kind) {
      case Frame.start:
        final j = json();
        files = j['files'] as int;
        total = j['bytes'] as int;
        changed();
      case Frame.file:
        final j = json();
        final parts = p.split(safePath(j['p'] as String));
        parts[0] = _roots[parts[0]] ??= p.basename(freeName(p.join(folder, parts[0])));
        final to = p.join(folder, p.joinAll(parts));
        current = p.joinAll(parts);
        if (j['d'] == true) {
          await Directory(to).create(recursive: true);
          return;
        }
        await Directory(p.dirname(to)).create(recursive: true);
        _to = to;
        _part = '$to.ingunpart';
        _open = await File(_part!).open(mode: FileMode.writeOnly);
      case Frame.data:
        await _open!.writeFrom(body);
        moved += body.length;
        if (moved - _told >= 2 << 20) _ack(_told = moved);
        changed();
      case Frame.end:
        await _open!.close();
        _open = null;
        await File(_part!).rename(_to!);
        _part = null;
      case Frame.done:
        _ack(moved);
        finish(JobState.done);
      case Frame.failed:
        await _drop();
        finish(JobState.failed, '${json()['why']}');
    }
  }

  Future<void> _drop() async {
    try {
      await _open?.close();
      _open = null;
      if (_part != null) await File(_part!).delete();
      _part = null;
    } on FileSystemException {
      // Nothing was written yet.
    }
  }

  @override
  void cancel() {
    super.cancel();
    _queue = _queue.then((_) => _drop());
  }

  /// Completes when everything that arrived is written.
  Future<void> get settled => _queue;
}
