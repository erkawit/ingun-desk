import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'pake.dart';

/// Carries small messages between two devices: over the internet by the
/// meeting server, or straight over the local network.
abstract class Wire {
  Stream<Map<String, dynamic>> get messages;
  void send(Map<String, Object?> m);
  Future<void> close();
}

/// A connection attempt that ended, with a text key that says why.
class LinkError implements Exception {
  const LinkError(this.why);
  final String why;
  @override
  String toString() => why;
}

const protocolVersion = 1;

/// Which of the host's doors the controller came through.
enum Door { ask, once, always, back }

/// Two devices that checked each other. Everything sent here is sealed; what
/// carries it cannot read or change it.
class Link {
  Link._(this._wire, this._keys, this._sid, this.door, [this.key]);
  final Wire _wire;
  final Keys _keys;
  final String _sid;
  final Door door;

  /// The host's side: the password that opened, as a number.
  final BigInt? key;

  /// Shown on both sides when a person has to accept.
  String get code => _keys.code;

  final _in = StreamController<Map<String, dynamic>>();
  Stream<Map<String, dynamic>> get messages => _in.stream;
  bool _closed = false;

  void send(Map<String, Object?> m) {
    if (!_closed) _wire.send({'t': 'x', 's': _sid, ..._keys.seal(m)});
  }

  void _take(Map<String, dynamic> m) {
    if (_closed || m['s'] != _sid) return;
    final o = _keys.open(m);
    if (o != null) _in.add(o);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    unawaited(_in.close());
    await _wire.close();
  }

  static List<int> _transcript(String sid, Uint8List c, Uint8List h, Uint8List shared, BigInt w) => [
        for (final part in [utf8.encode('ingun-desk-$protocolVersion'), utf8.encode(sid), c, h, shared, utf8.encode(w.toRadixString(16))])
          ...[part.length >> 8, part.length & 255, ...part],
      ];

  /// Knocks on a host's door. [w] is the password as a number, or null to have
  /// the person there asked.
  static Future<Link> dial(Wire wire, BigInt? w, {Duration timeout = const Duration(seconds: 12)}) async {
    final pake = Spake2(w ?? noPassword, controller: true);
    final got = StreamController<Map<String, dynamic>>();
    Link? link;
    final sub = wire.messages.listen((m) {
      if (link != null) return link._take(m);
      if (!got.isClosed) got.add(m);
    }, onDone: () {
      if (link != null) return unawaited(link.close());
      if (!got.isClosed) unawaited(got.close());
    }, onError: (Object _) {});
    final it = StreamIterator(got.stream);
    Future<Map<String, dynamic>> next(Set<String> kinds) async {
      while (await it.moveNext().timeout(timeout, onTimeout: () => throw const LinkError('noAnswer'))) {
        final m = it.current;
        if (m['t'] == 'no') throw LinkError(const {'password', 'locked', 'off', 'busy', 'version'}.contains(m['why']) ? m['why'] as String : 'refused');
        if (kinds.contains(m['t'])) return m;
      }
      throw const LinkError('noAnswer');
    }

    try {
      wire.send({'t': 'hi', 'v': protocolVersion, 'c': base64.encode(sha256.convert(pake.share).bytes)});
      final yo = await next({'yo'});
      final sid = '${yo['s']}';
      final doors = [
        for (final d in (yo['p'] as List? ?? const []).whereType<List<dynamic>>().take(4))
          if (d.length == 2 && d[0] is int && d[0] as int >= 0 && d[0] as int < Door.values.length) (Door.values[d[0] as int], base64.decode('${d[1]}')),
      ];
      final keys = <Door, Keys>{};
      for (final (d, share) in doors) {
        if ((d == Door.ask) != (w == null)) continue;
        keys[d] = Keys(_transcript(sid, pake.share, share, pake.shared(share), pake.w), controller: true);
      }
      if (keys.isEmpty) throw LinkError(w == null ? 'needPassword' : 'noPassword');
      wire.send({
        't': 'go',
        's': sid,
        'p': base64.encode(pake.share),
        'k': {for (final MapEntry(:key, :value) in keys.entries) '${key.index}': base64.encode(value.confirm)},
      });
      final ok = await next({'ok'});
      final door = Door.values[ok['door'] as int];
      // The first sealed message proves that the host has the keys too.
      final l = Link._(wire, keys[door]!, sid, door);
      if (l._keys.open(ok) == null) throw const LinkError('refused');
      link = l;
      return l;
    } catch (e) {
      await sub.cancel();
      await wire.close();
      if (e is LinkError) rethrow;
      throw const LinkError('refused');
    } finally {
      unawaited(it.cancel());
      if (!got.isClosed) unawaited(got.close());
    }
  }
}

/// The passwords that open this device right now.
typedef Doors = Map<Door, BigInt>;

/// Slows down whoever guesses passwords, across all connections.
class Guard {
  int _wrong = 0;
  DateTime _until = DateTime(2000), _last = DateTime(2000);
  bool get locked => DateTime.now().isBefore(_until);

  /// True when the one-time password should be replaced.
  bool wrong() {
    final now = DateTime.now();
    if (now.difference(_last).inHours >= 24) _wrong = 0;
    _last = now;
    _wrong++;
    if (_wrong % 5 != 0) return false;
    _until = now.add(Duration(minutes: 1 << (_wrong ~/ 5 - 1).clamp(0, 6)));
    return true;
  }

  /// Only for the password that stays. Whoever has a lesser one could else use
  /// it to go on guessing that one for ever.
  void right() => _wrong = 0;
}

/// The host's half of the handshake for one caller.
class Greeter {
  Greeter(this.wire, this.doors, this.guard, {required this.onLink, required this.onWrong, this.id = ''}) {
    _sub = wire.messages.listen(_take, onDone: _gone, onError: (Object _) {});
    _late = Timer(const Duration(seconds: 20), _gone);
  }

  final Wire wire;
  final String id;
  final Doors Function() doors;
  final Guard guard;
  final void Function(Link) onLink;
  final void Function() onWrong;
  late final StreamSubscription<Map<String, dynamic>> _sub;
  late final Timer _late;
  final _sid = randomToken(12);
  String? _commit;
  Map<Door, Spake2>? _pakes;
  Link? _link;

  void _gone() {
    _late.cancel();
    final l = _link;
    if (l != null) {
      unawaited(l.close());
      return;
    }
    unawaited(_sub.cancel());
    unawaited(wire.close());
  }

  void _no(String why) {
    wire.send({'t': 'no', 'why': why});
    // Let it leave before the line is cut.
    Timer(const Duration(milliseconds: 300), _gone);
  }

  void _take(Map<String, dynamic> m) {
    if (_link != null) return _link!._take(m);
    try {
      switch (m['t']) {
        // Somebody typed our network address and needs the ID for the password.
        case 'who' when _commit == null:
          wire.send({'t': 'me', 'id': id});
        case 'hi' when _commit == null:
          if (m['v'] != protocolVersion) return _no('version');
          final open = doors();
          if (open.isEmpty) return _no('off');
          if (guard.locked) return _no('locked');
          _commit = m['c'] as String;
          _pakes = {for (final MapEntry(:key, :value) in open.entries) key: Spake2(value, controller: false)};
          wire.send({
            't': 'yo',
            's': _sid,
            'p': [for (final MapEntry(:key, :value) in _pakes!.entries) [key.index, base64.encode(value.share)]],
          });
        case 'go' when _pakes != null && m['s'] == _sid:
          final pakes = _pakes!;
          _pakes = null;
          final share = base64.decode(m['p'] as String);
          // The caller had to settle on its half before it saw ours, so that
          // nobody can search for a half that gives a certain code.
          if (base64.encode(sha256.convert(share).bytes) != _commit) return _no('refused');
          if (guard.locked) return _no('locked');
          final proofs = m['k'] as Map;
          for (final MapEntry(key: door, value: pake) in pakes.entries) {
            final proof = proofs['${door.index}'];
            if (proof is! String) continue;
            final keys = Keys(Link._transcript(_sid, share, pake.share, pake.shared(share), pake.w), controller: false);
            if (!sameBytes(keys.confirm, base64.decode(proof))) continue;
            _late.cancel();
            if (door == Door.always) guard.right();
            wire.send({'t': 'ok', 's': _sid, 'door': door.index, ...keys.seal(const {})});
            onLink(_link = Link._(wire, keys, _sid, door, pake.w));
            return;
          }
          if (guard.wrong()) onWrong();
          _no('password');
      }
    } catch (_) {
      _no('refused');
    }
  }
}
