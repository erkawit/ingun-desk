import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'files.dart';
import 'injector_keys.dart';
import 'link.dart';
import 'session.dart';

class RemoteScreen {
  const RemoteScreen(this.id, this.name, this.width, this.height);
  final String id, name;
  final int width, height;
}

/// How the connection is doing.
class Stats {
  const Stats({this.fps = 0, this.kbps = 0, this.ms = 0, this.direct = true, this.width = 0, this.height = 0, this.codec = ''});
  final int fps, kbps, ms, width, height;
  final bool direct;
  final String codec;
}

/// A folder of the other device.
class RemoteFolder {
  const RemoteFolder(this.path, this.up, this.separator, this.items);
  final String path, separator;
  final String? up;
  final List<Item> items;
  String child(Item i) => i.path ?? (path.endsWith(separator) ? '$path${i.name}' : '$path$separator${i.name}');
}

/// This device looks at another one.
class ClientSession extends Session {
  ClientSession(super.link, {required this.me, required this.ice, required this.dialAgain, this.filesOnly = false, this.quality = Quality.auto}) {
    _listen();
  }

  final Map<String, Object?> me;
  final List<Map<String, dynamic>> ice;
  final bool filesOnly;
  Quality quality;

  /// Makes a new line to the same device with the pass it gave us.
  final Future<Link> Function(String pass) dialAgain;
  final renderer = RTCVideoRenderer();
  StreamSubscription<Map<String, dynamic>>? _sub;
  List<RemoteScreen> screens = const [];
  String? screenId, _back;
  Stats stats = const Stats();
  bool viewOnly = false, muted = false;
  bool get canControl => perms.control && !viewOnly && phase == Phase.live;
  Timer? _statTimer, _patience, _lost;
  MediaStream? _stream;
  String? _picture;
  bool _ready = false;
  int _tries = 0;

  void _listen() {
    phase = _back == null ? Phase.waiting : Phase.lost;
    _sub = link.messages.listen((m) => unawaited(_onLink(m)), onDone: () {
      if (phase == Phase.waiting) unawaited(end('noAnswer', tellThem: false));
    });
    link.send({'t': 'me', ...me, 'files': filesOnly, 'q': quality.index});
    _patience?.cancel();
    // The person there needs time to answer.
    _patience = Timer(const Duration(seconds: 95), () => unawaited(end('noAnswer')));
  }

  Future<void> _onLink(Map<String, dynamic> m) async {
    if (over) return;
    try {
      switch (m['t']) {
        case 'yes':
          peerId = plain(m['id'], 10);
          peerName = plain(m['name'], 40);
          peerOs = plain(m['os'], 10);
          // Of version 1.0.0, which still let itself be controlled.
          if (peerOs == 'android') return await end('noPhone');
          perms = Perms.of(m['perms']);
          _screens(m['screens']);
          screenId = m['screen'] as String?;
          _back = m['back'] as String?;
          if (phase == Phase.waiting) phase = Phase.connecting;
          _patience?.cancel();
          _patience = Timer(const Duration(seconds: 40), () => unawaited(end('noRoute')));
          touch();
        case 'sdp':
          if (!_ready) {
            await setUpWebRtc();
            await renderer.initialize();
            _ready = true;
          }
          final c = await openPeer(ice);
          _stream = null;
          _picture = null;
          c.onDataChannel = useChannel;
          c.onTrack = (e) {
            if (e.streams.isEmpty || over) return;
            _stream = e.streams.first;
            if (e.track.kind == 'video') _picture = e.track.id;
          };
          await describe(m);
          if (over) return;
          // Not in onTrack: the plugin tells of a track before it has stored
          // its stream, and a renderer given a stream the plugin does not know
          // yet stays black for good.
          await renderer.setSrcObject(stream: _stream, trackId: _picture);
          touch();
          final a = await c.createAnswer();
          await c.setLocalDescription(a);
          link.send({'t': 'sdp', 'type': a.type, 'sdp': a.sdp});
        case 'ice':
          await onIce(m);
        case 'bye':
          final w = '${m['why']}';
          await end(const {'denied', 'noScreen', 'noRoute', 'noAnswer'}.contains(w) ? w : 'left', tellThem: false);
      }
    } catch (e) {
      debugPrint('client: $e');
      await end(e is LinkError ? e.why : 'failed');
    }
  }

  void _screens(Object? l) => screens = [
        for (final s in (l as List? ?? const []).whereType<Map<dynamic, dynamic>>()) RemoteScreen('${s['id']}', '${s['name']}', s['w'] as int, s['h'] as int),
      ];

  @override
  void onPeer(RTCPeerConnectionState s) {
    switch (s) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        _lost?.cancel();
        if (phase == Phase.lost && ctl != null) phase = Phase.live;
        touch();
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        // Often back within a moment.
        phase = Phase.lost;
        touch();
        _lost?.cancel();
        _lost = Timer(const Duration(seconds: 6), () => unawaited(_return()));
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        if (phase == Phase.connecting) {
          unawaited(end('noRoute'));
        } else {
          unawaited(_return());
        }
      default:
    }
  }

  bool _returning = false;

  /// Connects again without asking anyone.
  Future<void> _return() async {
    final pass = _back;
    if (over || _returning) return;
    if (pass == null) return end('lost', tellThem: false);
    _returning = true;
    _lost?.cancel();
    phase = Phase.lost;
    touch();
    await _sub?.cancel();
    await closePeer();
    await link.close();
    while (!over && _tries++ < 8) {
      try {
        link = await dialAgain(pass);
        _returning = false;
        if (over) return await link.close();
        return _listen();
      } on LinkError catch (e) {
        if (e.why == 'password' || e.why == 'noPassword' || e.why == 'off') break;
      }
      await Future<void>.delayed(Duration(seconds: _tries.clamp(1, 5)));
    }
    _returning = false;
    await end('lost', tellThem: false);
  }

  @override
  void onOpen() {
    phase = Phase.live;
    _tries = 0;
    _patience?.cancel();
    touch();
    watchClipboard();
    _statTimer?.cancel();
    _statTimer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_look()));
  }

  num _bytes = 0;
  Future<void> _look() async {
    final c = pc;
    if (c == null || phase != Phase.live) return;
    final all = await c.getStats();
    final by = {for (final r in all) r.id: r};
    num fps = 0, bytes = 0, w = 0, h = 0, ms = 0;
    var direct = true, codec = '';
    for (final r in all) {
      final v = r.values;
      if (r.type == 'inbound-rtp' && v['kind'] == 'video') {
        fps = v['framesPerSecond'] as num? ?? 0;
        w = v['frameWidth'] as num? ?? 0;
        h = v['frameHeight'] as num? ?? 0;
        codec = '${by[v['codecId']]?.values['mimeType'] ?? ''}'.split('/').last;
      }
      if (r.type == 'transport') {
        bytes = v['bytesReceived'] as num? ?? 0;
        final pair = by[v['selectedCandidatePairId']]?.values;
        ms = (pair?['currentRoundTripTime'] as num? ?? 0) * 1000;
        final kinds = [by[pair?['localCandidateId']]?.values['candidateType'], by[pair?['remoteCandidateId']]?.values['candidateType']];
        direct = !kinds.contains('relay');
      }
    }
    final kbps = _bytes == 0 ? 0 : (bytes - _bytes) * 8 / 1000;
    _bytes = bytes;
    if (over) return;
    stats = Stats(fps: fps.round(), kbps: kbps.round().clamp(0, 1 << 30), ms: ms.round(), direct: direct, width: w.round(), height: h.round(), codec: codec);
    touch();
  }

  // ---- Mouse and keyboard

  int _n = 0;
  (double, double) at = (0.5, 0.5);
  bool _sending = false, _again = false;

  void move(double x, double y) {
    at = (x.clamp(0, 1).toDouble(), y.clamp(0, 1).toDouble());
    if (!canControl) return;
    // A fast mouse makes more moves than are of use; the last one counts.
    if (_sending) {
      _again = true;
      return;
    }
    _sending = true;
    final b = ByteData(8)
      ..setUint16(0, (at.$1 * 65535).round())
      ..setUint16(2, (at.$2 * 65535).round())
      ..setUint32(4, ++_n);
    final c = ptr;
    unawaited((c == null || c.state != RTCDataChannelState.RTCDataChannelOpen ? Future<void>.value() : c.send(RTCDataChannelMessage.fromBinary(b.buffer.asUint8List()))).catchError((Object _) {}).whenComplete(() {
      _sending = false;
      if (_again) {
        _again = false;
        move(at.$1, at.$2);
      }
    }));
  }

  void press(int button, bool down) {
    if (canControl) tell({'t': 'btn', 'b': button, 'd': down, 'x': at.$1, 'y': at.$2, 'n': ++_n});
  }

  void click(int button) {
    press(button, true);
    press(button, false);
  }

  void wheel(double dx, double dy) {
    if (canControl) tell({'t': 'wheel', 'x': dx, 'y': dy});
  }

  void key(int usage, bool down) {
    if (canControl) tell({'t': 'key', 'u': usage, 'd': down});
  }

  /// Presses keys together, such as Control, Alt and Delete.
  void chord(List<int> usages) {
    for (final u in usages) {
      key(u, true);
    }
    for (final u in usages.reversed) {
      key(u, false);
    }
  }

  void typeText(String s) {
    if (canControl && s.isNotEmpty) tell({'t': 'text', 's': s});
  }

  void releaseKeys() => tell({'t': 'up'});
  void act(String what) => tell({'t': 'act', 'a': what});
  void taskManager() => chord(peerOs == 'macos' ? const [Usb.meta, Usb.alt, Usb.escape] : const [Usb.control, Usb.shift, Usb.escape]);

  void set({Quality? quality, String? screen}) {
    if (quality != null) this.quality = quality;
    if (screen != null) screenId = screen;
    tell({'t': 'set', 'q': this.quality.index, 'screen': ?screen});
    touch();
  }

  void mute(bool v) {
    muted = v;
    for (final t in _stream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !v;
    }
    touch();
  }

  // ---- Files

  /// Wait until the other side is ready to take them.
  final _uploads = <int, List<String>>{};
  final _asked = <int, (Completer<RemoteFolder>, List<Item>)>{};
  int _q = 0;

  Future<RemoteFolder> _ask(Map<String, Object?> m) {
    final q = ++_q;
    final c = Completer<RemoteFolder>();
    _asked[q] = (c, []);
    tell({...m, 'q': q});
    return c.future.timeout(const Duration(seconds: 30), onTimeout: () {
      _asked.remove(q);
      throw const LinkError('noAnswer');
    });
  }

  Future<RemoteFolder> list(String path) => _ask({'t': 'ls', 'path': path});
  Future<void> makeFolder(String path, String name) => _ask({'t': 'mkdir', 'path': path, 'name': name});

  /// Copies files from there into [folder] here.
  void download(List<String> paths, String folder) {
    final id = newJob();
    takeFiles(id, paths.map((x) => x.split(RegExp(r'[/\\]')).last).join(', '), folder);
    tell({'t': 'get', 'j': id, 'paths': paths});
  }

  /// Copies files from here into [folder] there.
  void upload(List<String> paths, String folder) {
    final id = newJob();
    tell({'t': 'put', 'j': id, 'to': folder, 'name': paths.map((x) => x.split(RegExp(r'[/\\]')).last).join(', ')});
    _uploads[id] = paths;
  }

  @override
  Future<void> onMessage(Map<String, dynamic> m) async {
    switch (m['t']) {
      case 'perms':
        perms = Perms.of(m);
        touch();
      case 'ready':
        final paths = _uploads.remove(m['j']);
        if (paths != null) unawaited(sendFiles(m['j'] as int, paths));
      case 'screen':
        screenId = m['id'] as String?;
        touch();
      case 'ls.r':
        final a = _asked[m['q']];
        if (a == null) return;
        final (done, items) = a;
        if (m['err'] != null) {
          _asked.remove(m['q']);
          return done.completeError(LinkError('${m['err']}'));
        }
        items.addAll([for (final i in m['i'] as List) ?Item.of(i)]);
        if (m['more'] == true) return;
        _asked.remove(m['q']);
        done.complete(RemoteFolder('${m['path']}', m['up'] as String?, '${m['sep'] ?? '/'}', items));
    }
  }

  @override
  Future<void> cleanUp() async {
    _statTimer?.cancel();
    _patience?.cancel();
    _lost?.cancel();
    await _sub?.cancel();
    for (final (c, _) in _asked.values) {
      c.completeError(const LinkError('lost'));
    }
    _asked.clear();
    if (_ready) {
      renderer.srcObject = null;
      await renderer.dispose();
    }
  }
}
