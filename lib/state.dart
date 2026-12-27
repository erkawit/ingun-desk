import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale, WidgetsBinding;
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/client.dart';
import 'core/config.dart';
import 'core/host.dart';
import 'core/lan.dart';
import 'core/link.dart';
import 'core/meet.dart';
import 'core/native.dart';
import 'core/pake.dart';
import 'core/session.dart';
import 'updates.dart';

late AppState app;

String get systemName => Platform.operatingSystem;

/// A device that was connected to before.
class Peer {
  Peer(this.id, {this.name = '', this.alias = '', this.os = '', this.favorite = false, this.last = 0, this.key, this.address});
  final String id;
  String name, alias, os;
  bool favorite;
  int last;

  /// The saved password, in the form that only opens this one device.
  String? key;

  /// Where it was reached by its network address instead of its ID.
  String? address;
  String get label => alias.isNotEmpty ? alias : (name.isNotEmpty ? name : (address ?? spaced(id)));

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'alias': alias, 'os': os, 'favorite': favorite, 'last': last, 'key': ?key, 'address': ?address};
  static Peer? of(Object? j) => j is Map && j['id'] is String
      ? Peer(j['id'] as String,
          name: '${j['name'] ?? ''}', alias: '${j['alias'] ?? ''}', os: '${j['os'] ?? ''}', favorite: j['favorite'] == true, last: j['last'] as int? ?? 0, key: j['key'] as String?, address: j['address'] as String?)
      : null;
}

/// "123456789" as "123 456 789".
String spaced(String id) => id.replaceAllMapped(RegExp(r'.{3}(?=.)'), (m) => '${m[0]} ');

/// What was typed: an ID, or a network address with or without a port.
({String? id, String? host, int port})? readTarget(String s) {
  final t = s.replaceAll(RegExp(r'[\s\-]'), '');
  if (RegExp(r'^\d{9}$').hasMatch(t)) return (id: t, host: null, port: 0);
  final m = RegExp(r'^([A-Za-z0-9.\-]+)(?::(\d{1,5}))?$').firstMatch(s.trim());
  if (m == null || !m[1]!.contains(RegExp(r'[.A-Za-z]'))) return null;
  final port = int.parse(m[2] ?? '$lanPort');
  return port < 1 || port > 65535 ? null : (id: null, host: m[1], port: port);
}

class AppState extends ChangeNotifier {
  AppState(this.dataDir);
  final String dataDir;
  final updates = Updates();

  // ---- What the person chose

  late String id, name;
  String? language;
  ThemeMode theme = ThemeMode.system;
  double textScale = 1;
  bool bold = false;

  /// Others may connect to this device at all.
  bool open = true;

  /// Without a password, the person here is asked.
  bool askOpen = true;
  Perms allowed = const Perms();

  /// The password that stays, as [passwordKey]; null = none.
  String? alwaysKey;
  Quality quality = Quality.auto;
  bool swapCommand = true, saveLog = true;

  /// Closing the window leaves the app reachable.
  bool stay = true;
  MeetServer? ownServer;
  final peers = <Peer>[];

  String get lang {
    if (language != null) return language!;
    final l = WidgetsBinding.instance.platformDispatcher.locales;
    return l.any((x) => x == l.first && x.languageCode == 'th') ? 'th' : 'en';
  }

  Locale get locale => Locale(lang);

  // ---- Starting and saving

  static Future<void> load() async {
    final own = Platform.environment['INGUN_DESK_DATA'];
    final dir = own ?? (await getApplicationSupportDirectory()).path;
    app = AppState(dir);
    await app._read();
  }

  File get _file => File(p.join(dataDir, 'settings.json'));

  Future<void> _read() async {
    var j = const <String, dynamic>{};
    try {
      j = jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
    } on FileSystemException {
      // The first start.
    } on FormatException {
      try {
        await _file.copy('${_file.path}.damaged');
      } on FileSystemException {
        // Nothing to keep.
      }
    }
    final fresh = j['id'] is! String;
    id = fresh ? '${100000000 + Random.secure().nextInt(900000000)}' : j['id'] as String;
    name = '${j['name'] ?? await _deviceName()}';
    language = j['language'] as String?;
    theme = ThemeMode.values.asNameMap()[j['theme']] ?? ThemeMode.system;
    textScale = (j['textScale'] as num? ?? 1).toDouble();
    bold = j['bold'] == true;
    open = j['open'] != false;
    askOpen = j['askOpen'] != false;
    allowed = Perms.of(j['allowed']);
    alwaysKey = j['alwaysKey'] as String?;
    quality = Quality.values.asNameMap()[j['quality']] ?? Quality.auto;
    swapCommand = j['swapCommand'] != false;
    stay = j['stay'] != false;
    if (j['server'] case {'url': final String u, 'key': final String k}) ownServer = MeetServer(u, k);
    config = Config.of(j['config']) ?? Config.standard;
    peers.addAll([for (final x in j['peers'] as List? ?? const []) ?Peer.of(x)]);
    if (fresh) await save();
  }

  static Future<String> _deviceName() async {
    if (Platform.isAndroid) return await Native.call<String>('deviceName') ?? 'Android';
    return Platform.localHostname.replaceFirst(RegExp(r'\.(local|lan|home)$'), '');
  }

  Timer? _saveTimer;
  void saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () => unawaited(save()));
  }

  Future<void> _saving = Future.value();
  Future<void> save() => _saving = _saving.then((_) => _write());
  Future<void> _write() async {
    _saveTimer?.cancel();
    try {
      await Directory(dataDir).create(recursive: true);
      final t = File('${_file.path}.tmp');
      await t.writeAsString('', flush: true);
      // Only this account may read it.
      if (!Platform.isWindows && !Platform.isAndroid) await Process.run('chmod', ['600', t.path]);
      await t.writeAsString(
          const JsonEncoder.withIndent(' ').convert({
            'id': id,
            'name': name,
            'language': ?language,
            'theme': theme.name,
            'textScale': textScale,
            'bold': bold,
            'open': open,
            'askOpen': askOpen,
            'allowed': allowed.toJson(),
            'alwaysKey': ?alwaysKey,
            'quality': quality.name,
            'swapCommand': swapCommand,
            'stay': stay,
            if (ownServer case final s?) 'server': {'url': s.url, 'key': s.key},
            'config': config.toJson(),
            'peers': [for (final x in peers) x.toJson()],
          }),
          flush: true);
      await t.rename(_file.path);
    } on FileSystemException catch (e) {
      debugPrint('settings: $e');
    }
  }

  /// Changes a setting, shows it and keeps it.
  void change(void Function() f) {
    f();
    notifyListeners();
    saveSoon();
  }

  void touch() => notifyListeners();

  // ---- A line of text at the bottom of the window

  final notices = StreamController<String>.broadcast();
  void say(String text) => notices.add(text);

  // ---- Being found

  Config config = Config.standard;
  late final Meet meet = Meet(ownServer ?? config.meet);
  LanDesk? _lan;
  final guard = Guard();
  bool get online => meet.online;
  int get lanPortOpen => _lan?.port ?? 0;

  /// Other tests of the app on one computer use other ports.
  static int get _port => int.tryParse(Platform.environment['INGUN_DESK_PORT'] ?? '') ?? lanPort;

  Future<void> startServices() async {
    await freshPassword();
    meet.addListener(notifyListeners);
    if (Platform.environment['INGUN_DESK_CLOUD'] != 'off') {
      CloudDesk(meet, id, _caller, () => open);
      meet.start();
      unawaited(_refreshConfig());
      Timer.periodic(const Duration(hours: 6), (_) => unawaited(_refreshConfig()));
    }
    _lan = LanDesk(info: () => {'id': id, 'name': name, 'os': systemName}, onCaller: _caller, awake: () => open, wanted: _port);
    await _lan!.start();
    keepAwake();
    notifyListeners();
  }

  /// Android lets an app listen in the background only with a visible notice.
  void keepAwake() {
    if (Platform.isAndroid) Native.send(open ? 'listen' : 'unlisten', {'id': spaced(id)});
  }

  Future<void> _refreshConfig() async {
    final c = await Config.fetch();
    if (c == null) return;
    config = c;
    saveSoon();
    if (ownServer == null) await meet.move(c.meet);
  }

  Future<void> useServer(MeetServer? s) async {
    change(() => ownServer = s);
    await meet.move(s ?? config.meet);
  }

  // ---- Passwords

  String oncePassword = '';
  String? _onceKey;

  /// Letters and digits that nobody mistakes for one another.
  Future<void> freshPassword() async {
    const from = 'abcdefghjkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    final fresh = List.generate(6, (_) => from[r.nextInt(from.length)]).join();
    final key = await compute(passwordKey, (fresh, id));
    oncePassword = fresh;
    _onceKey = key;
    notifyListeners();
  }

  Future<void> setAlways(String? password) async {
    final key = password == null ? null : await compute(passwordKey, (password, id));
    change(() => alwaysKey = key);
  }

  static BigInt _big(String hex) => BigInt.parse(hex, radix: 16);
  final _backs = <String, DateTime>{};
  Doors _doors() {
    _backs.removeWhere((_, until) => DateTime.now().isAfter(until));
    return {
      if (askOpen) Door.ask: noPassword,
      if (_onceKey case final k?) Door.once: _big(k),
      if (alwaysKey case final k?) Door.always: _big(k),
      // One pass at a time; the newest is the one that may be needed.
      if (_backs.isNotEmpty) Door.back: _big(_backs.keys.last),
    };
  }

  // ---- Others look at this device

  final hosts = <HostSession>[];

  /// Those who wait for the person here to agree.
  Iterable<HostSession> get asking => hosts.where((h) => h.phase == Phase.waiting && h.link.door == Door.ask && h.peerId.isNotEmpty);

  void _caller(Wire w) => Greeter(w, _doors, guard, onLink: _arrived, onWrong: () => unawaited(freshPassword()), id: id);

  Future<void> _arrived(Link link) async {
    if (hosts.where((h) => !h.over).length >= 4) {
      link.send(const {'t': 'bye', 'why': 'denied'});
      return link.close();
    }
    final back = await _pass();
    final h = HostSession(link, me: {'id': id, 'name': name, 'os': systemName}, ice: config.ice, allowed: allowed, backPass: back.$1, swapCommand: swapCommand);
    hosts.add(h);
    h.addListener(() {
      if (h.phase == Phase.ended) {
        hosts.remove(h);
        if (h.why != 'left' && h.why != 'stopped' && h.why != 'denied') {
          // It may come back by itself for a while.
          _backs[back.$2] = DateTime.now().add(const Duration(minutes: 3));
        } else {
          _backs.remove(back.$2);
        }
        if (h.why == 'noScreen') say('noScreen');
        // The one-time password was seen by somebody who has now left.
        if (h.link.door == Door.once && h.why == 'left') unawaited(freshPassword());
      }
      notifyListeners();
    });
    await h.known.timeout(const Duration(seconds: 15), onTimeout: () => h.end('failed'));
    if (h.over) return;
    if (link.door == Door.back) {
      // The broken connection that this one takes the place of.
      for (final old in hosts.where((x) => x != h && x.peerId == h.peerId && x.phase != Phase.waiting).toList()) {
        unawaited(old.end('stopped', tellThem: false));
      }
    }
    _backs[back.$2] = DateTime.now().add(const Duration(hours: 24));
    if (link.door == Door.ask) {
      notifyListeners();
      onKnock?.call(h);
      return;
    }
    if (Platform.isAndroid) onKnock?.call(h);
    await h.accept();
  }

  /// Brings the window up, or shows a notice.
  void Function(HostSession)? onKnock;

  Future<(String, String)> _pass() async {
    final pass = randomToken();
    return (pass, await compute(passwordKey, (pass, id)));
  }

  // ---- Looking at others

  final clients = <ClientSession>[];

  /// The tab in front: null is the start page.
  ClientSession? front;
  void show(ClientSession? c) {
    front = c;
    notifyListeners();
  }

  Peer peerFor(String id) => peers.firstWhere((x) => x.id == id, orElse: () => Peer(id));

  /// Finds the device and opens a line to it, by the shortest way.
  Future<Wire> _reach(String? id, String? host, int port) async {
    if (host != null) return SocketWire.connect(host, port);
    if (id == this.id) throw const LinkError('self');
    final near = await findLan(id: id, time: const Duration(milliseconds: 450)).cast<LanDevice?>().firstWhere((_) => true, orElse: () => null);
    if (near != null) {
      try {
        return await SocketWire.connect(near.address, near.port);
      } on LinkError {
        // A firewall there; the internet may still work.
      }
    }
    return CloudWire.open(meet, id!);
  }

  /// Connects to a device. Throws [LinkError] if it does not let us in.
  /// [password] null has the person there asked, or uses the saved one.
  Future<ClientSession> connect(String target, {String? password, bool remember = false, bool filesOnly = false}) async {
    final t = readTarget(target);
    if (t == null) throw const LinkError('badTarget');
    final known = t.id != null ? peerFor(t.id!) : peers.where((x) => x.address == target.trim()).firstOrNull;
    // A password is tied to the ID, which an address does not tell yet.
    var id = t.id ?? known?.id;
    id ??= await _idAt(t.host!, t.port);
    String? key;
    if (password != null && password.isNotEmpty) {
      key = await compute(passwordKey, (password, id));
    } else if (password == null) {
      key = known?.key;
    }
    final link = await Link.dial(await _reach(t.id, t.host, t.port), key == null ? null : _big(key));
    final s = ClientSession(
      link,
      me: {'id': this.id, 'name': name, 'os': systemName},
      ice: config.ice,
      filesOnly: filesOnly,
      quality: quality,
      dialAgain: (pass) async => Link.dial(await _reach(t.id, t.host, t.port), _big(await compute(passwordKey, (pass, id!)))),
    )..peerName = known == null || known.name.isEmpty && known.alias.isEmpty ? '' : known.label;
    clients.add(s);
    front = s;
    var kept = false;
    s.addListener(() {
      if (!kept && s.peerId.isNotEmpty) {
        kept = true;
        final x = peerFor(s.peerId)
          ..name = s.peerName
          ..os = s.peerOs
          ..last = DateTime.now().millisecondsSinceEpoch;
        if (t.host != null) x.address = target.trim();
        if (remember && link.door == Door.always) x.key = key;
        peers
          ..remove(x)
          ..insert(0, x);
        if (peers.length > 200) peers.removeLast();
        saveSoon();
      }
      if (s.phase == Phase.ended) {
        clients.remove(s);
        if (front == s) front = null;
        final why = s.why;
        if (why != null && why != 'stopped') say(why);
      }
      notifyListeners();
    });
    notifyListeners();
    return s;
  }

  static Future<String> _idAt(String host, int port) async {
    final a = await InternetAddress.lookup(host).onError<SocketException>((_, _) => throw const LinkError('noAnswer'));
    final w = await SocketWire.connect(a.first.address, port);
    try {
      w.send(const {'t': 'who'});
      final m = await w.messages.firstWhere((m) => m['t'] == 'me').timeout(const Duration(seconds: 5));
      return '${m['id']}';
    } catch (_) {
      throw const LinkError('noAnswer');
    } finally {
      await w.close();
    }
  }

  void forget(Peer x) => change(() => peers.remove(x));

  /// Everything ends before the app closes.
  Future<void> shutDown() async {
    await Future.wait([for (final s in <Session>[...hosts, ...clients]) s.end('left')]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
    await save();
  }
}
