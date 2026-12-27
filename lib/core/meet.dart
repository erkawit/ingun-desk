import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show ChangeNotifier, debugPrint;

import 'link.dart';
import 'pake.dart';

/// Where devices find each other. The address comes with the app and can be
/// changed by the product's website or in the settings, see config.dart.
class MeetServer {
  const MeetServer(this.url, this.key);

  /// A Supabase project; only its Realtime broadcast is used.
  final String url, key;
  bool get usable => url.startsWith('http') && key.isNotEmpty;
  @override
  bool operator ==(Object other) => other is MeetServer && other.url == url && other.key == key;
  @override
  int get hashCode => Object.hash(url, key);
}

/// One connection to the meeting server, shared by all that this app does
/// there. It passes messages on to whoever listens to a topic, and keeps none.
class Meet extends ChangeNotifier {
  Meet(this.server);
  MeetServer server;
  WebSocket? _ws;
  final _topics = <String, StreamController<Map<String, dynamic>>>{};
  final _joined = <String, Completer<void>>{};
  int _ref = 0, _tries = 0;
  Timer? _beat, _again;
  bool _closed = false, _connecting = false, _heard = true;
  bool online = false;

  void start() {
    _closed = false;
    unawaited(_connect());
  }

  Future<void> move(MeetServer to) async {
    if (to == server) return;
    server = to;
    _tries = 0;
    _again?.cancel();
    await _ws?.close();
    if (!_connecting) unawaited(_connect());
  }

  Future<void> _connect() async {
    if (_closed || _connecting || _ws != null || !server.usable) return;
    _connecting = true;
    try {
      final u = Uri.parse(server.url);
      final base = u.replace(scheme: u.scheme == 'http' ? 'ws' : 'wss', path: '/realtime/v1/websocket', queryParameters: {'apikey': server.key, 'vsn': '1.0.0'});
      final ws = await WebSocket.connect('$base').timeout(const Duration(seconds: 15));
      if (_closed) {
        await ws.close();
        return;
      }
      _ws = ws;
      _heard = true;
      ws.listen(_take, onDone: () => _lost(ws), onError: (Object _) => _lost(ws), cancelOnError: true);
      _beat = Timer.periodic(const Duration(seconds: 25), (_) {
        // A phone that changed networks keeps a dead line open.
        if (!_heard) {
          unawaited(ws.close());
          return _lost(ws);
        }
        _heard = false;
        _put('phoenix', 'heartbeat', const {});
      });
      for (final t in _topics.keys) {
        _join(t);
      }
    } catch (e) {
      debugPrint('meet: $e');
      _retry();
    } finally {
      _connecting = false;
    }
  }

  void _lost(WebSocket ws) {
    if (_ws != ws) return;
    _ws = null;
    _beat?.cancel();
    for (final k in _joined.keys.toList()) {
      if (_joined[k]!.isCompleted) _joined[k] = Completer();
    }
    _online(false);
    _retry();
  }

  void _retry() {
    if (_closed) return;
    _again?.cancel();
    // Not all devices at once after the server was away.
    final wait = min(60, 1 << min(_tries++, 6)) * 1000 + Random().nextInt(1500);
    _again = Timer(Duration(milliseconds: wait), () => unawaited(_connect()));
  }

  void _online(bool v) {
    if (online == v || _closed) return;
    online = v;
    notifyListeners();
  }

  void _put(String topic, String event, Object payload) {
    final ref = '${++_ref}';
    _ws?.add(jsonEncode({'topic': topic, 'event': event, 'payload': payload, 'ref': ref, if (event == 'phx_join') 'join_ref': ref}));
  }

  void _join(String t) => _put('realtime:$t', 'phx_join', const {
        'config': {
          'broadcast': {'ack': false, 'self': false},
          'presence': {'enabled': false},
          'private': false,
        },
      });

  void _take(dynamic raw) {
    _heard = true;
    if (raw is! String) return;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final topic = '${m['topic']}'.replaceFirst('realtime:', '');
      final payload = m['payload'];
      switch (m['event']) {
        case 'phx_reply' when _topics.containsKey(topic) && payload is Map:
          if (payload['status'] == 'ok') {
            final j = _joined[topic];
            if (j != null && !j.isCompleted) j.complete();
            _tries = 0;
            _online(true);
          } else {
            debugPrint('meet: ${payload['response']}');
          }
        case 'phx_error' || 'phx_close' when _topics.containsKey(topic):
          Timer(const Duration(seconds: 2), () {
            if (_topics.containsKey(topic)) _join(topic);
          });
        case 'broadcast' when payload is Map && payload['payload'] is Map:
          _topics[topic]?.add((payload['payload'] as Map).cast<String, dynamic>());
      }
    } catch (e) {
      debugPrint('meet: $e');
    }
  }

  /// Listens to [topic] until [leave].
  Stream<Map<String, dynamic>> enter(String topic) {
    final c = _topics[topic] = StreamController.broadcast();
    _joined[topic] = Completer();
    if (_ws != null) _join(topic);
    return c.stream;
  }

  Future<void> entered(String topic) => _joined[topic]?.future ?? Future.value();

  void leave(String topic) {
    final c = _topics.remove(topic);
    if (c == null) return;
    _joined.remove(topic);
    _put('realtime:$topic', 'phx_leave', const {});
    unawaited(c.close());
  }

  /// To everyone who listens to [topic], which this app must have entered.
  void send(String topic, Map<String, Object?> m) => _put('realtime:$topic', 'broadcast', {'type': 'broadcast', 'event': 'm', 'payload': m});

  @override
  void dispose() {
    _closed = true;
    _again?.cancel();
    _beat?.cancel();
    unawaited(_ws?.close());
    super.dispose();
  }
}

String deskTopic(String id) => 'ingun-remote:$id';

/// The controller's line to the host [id]. Answers come over a topic of its
/// own with a name that cannot be guessed.
class CloudWire implements Wire {
  CloudWire._(this._meet, this._to, this._own, this._sub);
  final Meet _meet;
  final String _to, _own;
  final StreamSubscription<Map<String, dynamic>> _sub;
  final _in = StreamController<Map<String, dynamic>>();

  static Future<CloudWire> open(Meet meet, String id) async {
    final own = 'ingun-remote:r:${randomToken()}', to = deskTopic(id);
    // Our own device's topic stays entered.
    if (meet._topics.containsKey(to)) throw const LinkError('self');
    late final CloudWire w;
    final sub = meet.enter(own).listen((m) => w._in.add(m));
    w = CloudWire._(meet, to, own, sub);
    meet.enter(to);
    try {
      await Future.wait([meet.entered(own), meet.entered(to)]).timeout(const Duration(seconds: 8));
    } on TimeoutException {
      await w.close();
      throw const LinkError('offline');
    }
    return w;
  }

  @override
  Stream<Map<String, dynamic>> get messages => _in.stream;
  @override
  void send(Map<String, Object?> m) => _meet.send(_to, {...m, 'r': _own});
  @override
  Future<void> close() async {
    await _sub.cancel();
    _meet.leave(_own);
    _meet.leave(_to);
    if (!_in.isClosed) unawaited(_in.close());
  }
}

/// A caller at our own topic, as the host sees it.
class _Caller implements Wire {
  _Caller(this._desk, this._to);
  final CloudDesk _desk;
  final String _to;
  final _in = StreamController<Map<String, dynamic>>();
  Future<void>? _ready;
  @override
  Stream<Map<String, dynamic>> get messages => _in.stream;

  @override
  void send(Map<String, Object?> m) {
    // Entering takes a moment, only for the first message.
    final ready = _ready ??= () async {
      _desk.meet.enter(_to);
      await _desk.meet.entered(_to).timeout(const Duration(seconds: 8));
    }();
    unawaited(ready.then((_) => _desk.meet.send(_to, m), onError: (Object _) {}));
  }

  @override
  Future<void> close() async {
    if (_desk._callers.remove(_to) == null) return;
    _desk.meet.leave(_to);
    unawaited(_in.close());
  }
}

/// This device's place at the meeting server, where callers knock.
class CloudDesk {
  CloudDesk(this.meet, this.id, this.onCaller, this.awake) {
    _sub = meet.enter(deskTopic(id)).listen(_take);
  }
  final Meet meet;
  final String id;
  final void Function(Wire) onCaller;

  /// Whether this device takes calls at all.
  final bool Function() awake;
  late final StreamSubscription<Map<String, dynamic>> _sub;
  final _callers = <String, _Caller>{};

  void _take(Map<String, dynamic> m) {
    final from = m['r'];
    if (from is! String || !from.startsWith('ingun-remote:r:') || from.length > 60) return;
    final known = _callers[from];
    if (known != null) return known._in.add(m);
    if (!awake()) return;
    // A flood of callers must not use up this device.
    if (_callers.length >= 12) return;
    final t = m['t'];
    if (t != 'hi' && t != 'ping') return;
    final c = _callers[from] = _Caller(this, from);
    if (t == 'ping') {
      c.send(const {'t': 'pong'});
      Timer(const Duration(seconds: 3), () => unawaited(c.close()));
      return;
    }
    onCaller(c);
    c._in.add(m);
  }

  Future<void> close() async {
    await _sub.cancel();
    for (final c in _callers.values.toList()) {
      await c.close();
    }
    meet.leave(deskTopic(id));
  }
}

/// Whether the device [id] is reachable over the internet right now.
Future<bool> isOnline(Meet meet, String id) async {
  CloudWire? w;
  try {
    w = await CloudWire.open(meet, id);
    w.send(const {'t': 'ping'});
    return await w.messages.any((m) => m['t'] == 'pong').timeout(const Duration(seconds: 3));
  } catch (_) {
    return false;
  } finally {
    await w?.close();
  }
}
