import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Locale, WidgetsBinding;
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/account.dart';
import 'core/client.dart';
import 'core/config.dart';
import 'core/host.dart';
import 'core/lan.dart';
import 'core/link.dart';
import 'core/machine.dart';
import 'core/meet.dart';
import 'core/native.dart';
import 'core/files.dart' show privateFolder;
import 'core/pake.dart';
import 'core/passes.dart';
import 'core/session.dart';
import 'updates.dart';

late AppState app;

String get systemName => Platform.operatingSystem;

/// Whether others can connect to this device. A phone only controls computers.
bool canHost = !Platform.isAndroid;

/// A device that was connected to before.
class Peer {
  Peer(this.id, {this.name = '', this.alias = '', this.os = '', this.favorite = false, this.last = 0, this.changed = 0, this.key, this.address});
  final String id;
  String name, alias, os;
  bool favorite;

  /// When it was last connected to, and when the person changed what they
  /// call it or whether it is a favorite.
  int last, changed;

  /// The saved password, in the form that only opens this one device.
  String? key;

  /// Where it was reached by its network address instead of its ID.
  String? address;
  String get label => alias.isNotEmpty ? alias : (name.isNotEmpty ? name : (address ?? spaced(id)));

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'alias': alias, 'os': os, 'favorite': favorite, 'last': last, 'changed': changed, 'key': ?key, 'address': ?address};
  static Peer? of(Object? j) => j is Map && j['id'] is String
      ? Peer(j['id'] as String,
          name: '${j['name'] ?? ''}', alias: '${j['alias'] ?? ''}', os: '${j['os'] ?? ''}', favorite: j['favorite'] == true, last: j['last'] as int? ?? 0, changed: j['changed'] as int? ?? 0, key: j['key'] as String?, address: j['address'] as String?)
      : null;
}

/// "2256574536" as "225 657 4536".
String spaced(String id) => id.length <= 3 ? id : [id.substring(0, 3), if (id.length <= 6) id.substring(3) else ...[id.substring(3, 6), id.substring(6)]].join(' ');

/// What was typed: an ID, or a network address with or without a port.
({String? id, String? host, int port})? readTarget(String s) {
  final t = s.replaceAll(RegExp(r'[\s\-]'), '');
  if (RegExp(r'^[1-9]\d{9}$').hasMatch(t)) return (id: t, host: null, port: 0);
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
    privateFolder = dir;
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
    alwaysKey = j['alwaysKey'] as String?;
    final fresh = await _number(j);
    name = '${j['name'] ?? await _deviceName()}';
    language = j['language'] as String?;
    theme = ThemeMode.values.asNameMap()[j['theme']] ?? ThemeMode.system;
    textScale = (j['textScale'] as num? ?? 1).toDouble();
    bold = j['bold'] == true;
    open = j['open'] != false;
    askOpen = j['askOpen'] != false;
    allowed = Perms.of(j['allowed']);
    quality = Quality.values.asNameMap()[j['quality']] ?? Quality.auto;
    swapCommand = j['swapCommand'] != false;
    stay = j['stay'] != false;
    if (!canHost) {
      open = askOpen = false;
      alwaysKey = null;
    }
    if (j['server'] case {'url': final String u, 'key': final String k}) ownServer = MeetServer(u, k);
    config = Config.of(j['config']) ?? Config.standard;
    peers.addAll([for (final x in j['peers'] as List? ?? const []) ?Peer.of(x)]);
    account = Account.of(j['account'])?..onKey = saveSoon;
    mine.addAll([for (final x in j['mine'] as List? ?? const []) ?Peer.of(x)]);
    if (j['removed'] case final Map<String, dynamic> m) removed.addAll(m.cast<String, int>());
    if (fresh) await save();
  }

  /// The machine whose number [id] is, as [Machine.mark].
  String? _mark;

  /// The number that the register confirmed.
  String? _claimed;
  bool get registered => _claimed == id;
  var _machines = const <Machine>[];

  /// Finds this device's number: the kept one while the settings are on the
  /// machine they were made on, else the machine's own.
  Future<bool> _number(Map<String, dynamic> j) async {
    // A folder of its own is a device of its own.
    final own = Platform.environment.containsKey('INGUN_DESK_DATA') && !Platform.environment.containsKey('INGUN_DESK_MACHINE');
    _machines = own ? const [] : await findMachine();
    final old = j['id'];
    _mark = j['mark'] as String?;
    if (old is String && RegExp(r'^[1-9]\d{9}$').hasMatch(old) && (_machines.isEmpty || _machines.any((m) => m.mark == _mark))) {
      id = old;
      _claimed = j['claimed'] as String?;
      return false;
    }
    final m = _machines.firstOrNull;
    id = m?.id ?? '${1000000000 + (Random.secure().nextDouble() * 9000000000).floor()}';
    _mark = m?.mark;
    // It was made for another number.
    alwaysKey = null;
    return true;
  }

  /// Asks the register whether another machine has this number already.
  Future<void> _claim() async {
    final at = config.account, m = _machines.where((m) => m.mark == _mark).firstOrNull;
    if (!canHost || at == null || m == null || _claimed == id) return;
    try {
      final now = await Account.claim(at, proof: m.proof, wanted: id);
      if (!RegExp(r'^[1-9]\d{9}$').hasMatch(now)) return;
      _claimed = now;
      if (now != id) {
        id = now;
        if (alwaysKey != null) say('newId');
        alwaysKey = null;
        await freshPassword();
        await _desk?.close();
        _desk = CloudDesk(meet, id, _caller, () => open);
        notifyListeners();
      }
      saveSoon();
    } on LinkError catch (e) {
      debugPrint('number: $e');
    }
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
            'mark': ?_mark,
            'claimed': ?_claimed,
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
            'account': ?account?.toJson(),
            'mine': [for (final x in mine) x.toJson()],
            'removed': removed,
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
  CloudDesk? _desk;
  final guard = Guard();
  bool get online => meet.online;
  int get lanPortOpen => _lan?.port ?? 0;

  /// Other tests of the app on one computer use other ports.
  static int get _port => int.tryParse(Platform.environment['INGUN_DESK_PORT'] ?? '') ?? lanPort;

  Future<void> startServices() async {
    if (canHost) await freshPassword();
    meet.addListener(notifyListeners);
    if (Platform.environment['INGUN_DESK_CLOUD'] != 'off') {
      if (canHost) _desk = CloudDesk(meet, id, _caller, () => open);
      meet.start();
      unawaited(_refreshConfig());
      Timer.periodic(const Duration(hours: 6), (_) => unawaited(_refreshConfig()));
    }
    if (!canHost) return;
    _lan = LanDesk(info: () => {'id': id, 'name': name, 'os': systemName}, onCaller: _caller, awake: () => open, wanted: _port);
    await _lan!.start();
    notifyListeners();
  }

  Future<void> _refreshConfig() async {
    final c = await Config.fetch();
    if (c != null) {
      config = c;
      saveSoon();
      notifyListeners();
      if (ownServer == null) await meet.move(c.meet);
    }
    await _claim();
    await sync();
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
  final _passes = Passes();
  Doors _doors() {
    if (!canHost) return const {};
    return {
      if (askOpen) Door.ask: noPassword,
      if (_onceKey case final k?) Door.once: _big(k),
      if (alwaysKey case final k?) Door.always: _big(k),
      if (_passes.newest case final p?) Door.back: p.key,
    };
  }

  // ---- Others look at this device

  final hosts = <HostSession>[];

  /// Those who wait for the person here to agree.
  Iterable<HostSession> get asking => hosts.where((h) => h.phase == Phase.waiting && h.link.door == Door.ask && h.peerId.isNotEmpty);

  @visibleForTesting
  void caller(Wire w) => _caller(w);
  void _caller(Wire w) => Greeter(w, _doors, guard, onLink: _arrived, onWrong: () => unawaited(freshPassword()), id: id);

  Future<void> _arrived(Link link) async {
    // It opens once. Whoever used it has a pass now, should the line break.
    if (link.door == Door.once) unawaited(freshPassword());
    final from = link.door == Door.back ? _passes.find(link.key) : null;
    if (hosts.where((h) => !h.over).length >= 4 || link.door == Door.back && from == null) {
      link.send(const {'t': 'bye', 'why': 'denied'});
      return link.close();
    }
    final old = from?.session as HostSession?;
    final back = randomToken();
    final key = _big(await compute(passwordKey, (back, id)));
    final h = HostSession(link, me: {'id': id, 'name': name, 'os': systemName}, ice: config.ice, allowed: old?.perms ?? allowed, backPass: back, swapCommand: swapCommand);
    final pass = Pass(back, key, h, from);
    hosts.add(h);
    h.addListener(() {
      if (h.phase == Phase.live) _passes.arrived(pass);
      if (h.phase == Phase.ended) {
        hosts.remove(h);
        if (h.why != 'left' && h.why != 'stopped' && h.why != 'denied') {
          _passes.broke(pass);
        } else {
          _passes.ended(pass);
        }
        if (h.why == 'noScreen') say('noScreen');
      }
      notifyListeners();
    });
    await h.known.timeout(const Duration(seconds: 15), onTimeout: () => h.end('failed'));
    if (h.over) return;
    if (old != null) {
      // Let in for files alone, it does not get to see the screen.
      if (old.filesOnly && !h.filesOnly) return h.end('denied');
      // The broken connection that this one takes the place of.
      if (!old.over) unawaited(old.end('replaced', tellThem: false));
    }
    _passes.add(pass);
    if (link.door == Door.ask) {
      notifyListeners();
      onKnock?.call(h);
      return;
    }
    await h.accept();
  }

  /// Brings the window up, or shows a notice.
  void Function(HostSession)? onKnock;

  // ---- Looking at others

  final clients = <ClientSession>[];

  /// The tab in front: null is the start page.
  ClientSession? front;
  void show(ClientSession? c) {
    front = c;
    notifyListeners();
  }

  Peer peerFor(String id) => peers.followedBy(mine).firstWhere((x) => x.id == id, orElse: () => Peer(id));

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
        if (peers.length > 200) peers.remove(peers.lastWhere((x) => !x.favorite, orElse: () => peers.last));
        saveSoon();
        syncSoon();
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

  /// Another name, or whether it is a favorite.
  void editPeer(Peer x, void Function() f) {
    change(() {
      f();
      x.changed = _now;
      if (!peers.contains(x)) peers.add(x);
    });
    syncSoon();
  }

  void forget(Peer x) {
    change(() {
      peers.remove(x);
      removed[x.id] = _now;
    });
    syncSoon();
  }

  // ---- The IngUn account

  Account? account;

  /// The person's other devices.
  final mine = <Peer>[];

  /// What was taken off the list, and when, so that the account forgets too.
  final removed = <String, int>{};
  static int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<void> enter(Future<Account> Function(AccountServer) how) async {
    final a = await how(config.account!);
    a.onKey = saveSoon;
    change(() => account = a);
    await sync();
  }

  Timer? _syncTimer;
  void syncSoon() {
    if (account == null) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  /// Brings this device and the account to the same state. False if the
  /// account could not be reached.
  Future<bool> sync() => _syncing ??= _sync().whenComplete(() => _syncing = null);
  Future<bool>? _syncing;
  Future<bool> _sync() async {
    final a = account, at = config.account;
    if (a == null || at == null) return a == null;
    try {
      takeItems(await a.sync(at, 'desk', items()));
      saveSoon();
      return true;
    } on LinkError catch (e) {
      debugPrint('sync: $e');
      if (e.why == 'a.again' && account == a) {
        change(() => account = null);
        say('a.again');
      }
      return false;
    }
  }

  /// What the account should know. Passwords stay on this device.
  List<Item> items() => [
        // The others list what they can connect to.
        canHost ? Item('mine', id, {'name': name, 'os': systemName}, _now) : Item('mine', id, const {}, _now, gone: true),
        for (final x in peers) ...[
          if (x.changed > 0) Item('device', x.id, {'alias': x.alias, 'favorite': x.favorite}, x.changed),
          if (x.last > 0) Item('visit', x.id, {'name': x.name, 'os': x.os}, x.last),
        ],
        for (final MapEntry(:key, :value) in removed.entries)
          for (final kind in const ['device', 'visit']) Item(kind, key, const {}, value, gone: true),
        // More than the account takes at once would mean that it takes none.
      ].take(1000).toList();

  void takeItems(List<Item> l) {
    final own = {for (final x in mine) x.id: x};
    mine.clear();
    for (final i in l) {
      if (!RegExp(r'^[1-9]\d{9}$').hasMatch(i.key)) continue;
      if (i.kind == 'mine') {
        if (i.gone || i.key == id || i.value['os'] == 'android') continue;
        mine.add((own[i.key] ?? Peer(i.key))
          ..name = '${i.value['name'] ?? ''}'
          ..os = '${i.value['os'] ?? ''}');
        continue;
      }
      // Of a newer version of the app.
      if (i.kind != 'device' && i.kind != 'visit') continue;
      var x = peers.where((x) => x.id == i.key).firstOrNull;
      if (i.gone) {
        if (x != null && x.changed <= i.changed && x.last <= i.changed) peers.remove(x);
        continue;
      }
      if ((removed[i.key] ?? 0) >= i.changed) continue;
      if (x == null) peers.add(x = Peer(i.key));
      if (i.kind == 'device' && i.changed > x.changed) {
        x
          ..alias = '${i.value['alias'] ?? ''}'
          ..favorite = i.value['favorite'] == true
          ..changed = i.changed;
      } else if (i.kind == 'visit' && i.changed > x.last) {
        x
          ..name = '${i.value['name'] ?? ''}'
          ..os = '${i.value['os'] ?? ''}'
          ..last = i.changed;
      }
    }
    peers.sort((a, b) => b.last.compareTo(a.last));
    mine.sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    // The account knows by now.
    removed.removeWhere((_, at) => at < _now - 180 * 86400000);
    notifyListeners();
  }

  /// [clear] takes the lists off this device; the account keeps them. False
  /// if that would lose what the account does not have yet.
  Future<bool> leaveAccount({required bool clear}) async {
    final a = account, at = config.account;
    if (a == null || at == null) return true;
    try {
      await _syncing;
      await a.sync(at, 'desk', [...items().where((i) => i.kind != 'mine'), Item('mine', id, const {}, _now, gone: true)]);
      await a.signOut(at);
    } on LinkError catch (e) {
      debugPrint('sign out: $e');
      if (clear) return false;
    }
    _forgetAccount(clear: clear);
    return true;
  }

  Future<void> deleteAccount(String password) async {
    final at = config.account!;
    // Whoever sits here has to know it.
    final a = await Account.signIn(at, account!.email, password);
    await a.delete(at);
    _forgetAccount(clear: false);
  }

  void _forgetAccount({required bool clear}) {
    _syncTimer?.cancel();
    change(() {
      account = null;
      mine.clear();
      removed.clear();
      if (clear) peers.clear();
    });
  }

  /// Everything ends before the app closes.
  Future<void> shutDown() async {
    await Future.wait([for (final s in <Session>[...hosts, ...clients]) s.end('left')]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
    await save();
  }
}
