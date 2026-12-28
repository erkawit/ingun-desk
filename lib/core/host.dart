import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'files.dart';
import 'input/injector.dart';
import 'link.dart';
import 'native.dart';
import 'session.dart';

/// Somebody looks at this device.
class HostSession extends Session {
  HostSession(super.link, {required this.me, required this.ice, required Perms allowed, required this.backPass, required this.swapCommand}) {
    perms = allowed;
    phase = Phase.waiting;
    _sub = link.messages.listen((m) => unawaited(_onLink(m)), onDone: _linkClosed);
    _patience = Timer(const Duration(seconds: 90), () => unawaited(end('noAnswer')));
  }

  /// This device's name and system.
  final Map<String, Object?> me;
  final List<Map<String, dynamic>> ice;

  /// Lets this controller come back by itself when the connection breaks.
  final String backPass;

  /// Command on a Mac does what Control does elsewhere.
  final bool swapCommand;
  late final StreamSubscription<Map<String, dynamic>> _sub;
  late Timer _patience;
  bool filesOnly = false;

  /// Known once the other side said who it is.
  final _known = Completer<void>();
  Future<void> get known => _known.future;
  Injector? input;
  MediaStream? _stream;
  RTCRtpSender? _video;
  Quality quality = Quality.auto;
  List<ScreenInfo> screens = const [];
  String? screenId;
  bool paused = false;
  Timer? _lost;
  final started = DateTime.now();

  Future<void> _onLink(Map<String, dynamic> m) async {
    try {
      switch (m['t']) {
        case 'me':
          peerId = '${m['id']}';
          peerName = '${m['name']}';
          peerOs = '${m['os']}';
          filesOnly = m['files'] == true;
          quality = Quality.values.elementAtOrNull(m['q'] as int? ?? 0) ?? Quality.auto;
          if (!_known.isCompleted) _known.complete();
          touch();
        case 'sdp':
          // Begin with a sharp picture instead of working up to one; a slow
          // network brings it down within a second.
          m['sdp'] = '${m['sdp']}'.replaceAllMapped(RegExp(r'^a=rtpmap:(\d+) (?:VP8|VP9|H264|AV1)/90000\r?\n', multiLine: true), (r) => '${r[0]}a=fmtp:${r[1]} x-google-start-bitrate=${quality.kbps ~/ 3}\r\n');
          await describe(m);
        case 'ice':
          await onIce(m);
        case 'bye':
          await end('left', tellThem: false);
      }
    } catch (e) {
      debugPrint('host: $e');
    }
  }

  void _linkClosed() {
    // Before the peer connection stands, everything depends on this line.
    if (phase == Phase.waiting || phase == Phase.connecting) unawaited(end('left', tellThem: false));
  }

  Future<void> refuse() => end('denied');

  /// Shows the screen from here on. The person agreed, or the password did.
  Future<void> accept() async {
    if (over || phase != Phase.waiting) return;
    phase = Phase.connecting;
    _patience.cancel();
    touch();
    try {
      // Android and Wayland ask the person first, who may take their time.
      if (!filesOnly) await _openScreen();
      if (over) return;
      _patience = Timer(const Duration(seconds: 40), () => unawaited(end('noRoute')));
      link.send({'t': 'yes', ...me, 'perms': _perms, 'screens': _screenList, 'screen': screenId, 'back': backPass});
      final c = await openPeer(ice);
      if (_stream case final s?) {
        for (final t in s.getTracks()) {
          final sender = await c.addTrack(t, s);
          if (t.kind == 'video') _video = sender;
        }
      }
      useChannel(await c.createDataChannel('ctl', RTCDataChannelInit()));
      // Where the mouse was a moment ago is of no use to anyone.
      useChannel(await c.createDataChannel('ptr', RTCDataChannelInit()
        ..ordered = false
        ..maxRetransmits = 0));
      useChannel(await c.createDataChannel('file', RTCDataChannelInit()));
      final offer = await c.createOffer();
      await c.setLocalDescription(offer);
      link.send({'t': 'sdp', 'type': offer.type, 'sdp': offer.sdp});
    } catch (e) {
      debugPrint('host: $e');
      await end(e is LinkError ? e.why : 'noScreen');
    }
  }

  Map<String, Object?> get _perms => {...perms.toJson(), 'control': perms.control && input != null && _mayControl};
  List<Object?> get _screenList => [for (final s in screens) {'id': s.id, 'name': s.name, 'w': s.width.round(), 'h': s.height.round()}];
  bool _mayControl = false;

  /// macOS and Android let the person allow control while connected.
  Future<void> checkControl() async {
    final now = input != null && await input!.allowed;
    if (now == _mayControl) return;
    _mayControl = now;
    tell({'t': 'perms', ..._perms});
    touch();
  }

  bool get mayControl => _mayControl;
  Timer? _control;

  Future<void> _openScreen() async {
    input = Injector.create();
    _mayControl = input != null && await input!.allowed;
    if (input is AndroidInjector) await (input as AndroidInjector).measure();
    screens = input?.screens() ?? const [];
    final first = screens.where((s) => s.primary).firstOrNull ?? screens.firstOrNull;
    screenId = first?.id;
    input?.screen = first;
    if (Platform.isAndroid) {
      if (await Native.call<bool>('toFront', {'name': peerName}) == false) throw const LinkError('noAnswer');
      if (!await Helper.requestCapturePermission(fullScreenOnly: true)) throw const LinkError('denied');
      // Android shows the screen only to an app with a visible notice.
      await Native.call<void>('startSharing', {'name': peerName});
    }
    _stream = await _capture();
    _control = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(checkControl()));
  }

  Future<MediaStream> _capture() async {
    await setUpWebRtc();
    var id = screenId;
    if (!Platform.isAndroid) {
      // The capture finds a screen only after it was listed.
      final l = await desktopCapturer.getSources(types: [SourceType.Screen]);
      if (l.isEmpty) throw const LinkError('noScreen');
      if (!l.any((s) => s.id == id)) id = l.first.id;
    }
    return navigator.mediaDevices.getDisplayMedia({
      'video': Platform.isAndroid
          ? true
          : {
              'deviceId': {'exact': id},
              'mandatory': {'frameRate': quality.fps.toDouble()},
            },
      // A Mac's sound cannot be recorded this way.
      'audio': perms.audio && _stream == null && (Platform.isWindows || Platform.isLinux),
    });
  }

  Future<void> _tune() async {
    // Parameters read before the connection stood would be refused.
    final v = (await pc?.getSenders())?.where((s) => s.senderId == _video?.senderId).firstOrNull;
    if (v == null) return;
    final p = v.parameters;
    p.degradationPreference = quality == Quality.smooth ? RTCDegradationPreference.MAINTAIN_FRAMERATE : RTCDegradationPreference.MAINTAIN_RESOLUTION;
    for (final e in p.encodings ?? const <RTCRtpEncoding>[]) {
      e
        ..active = !paused
        ..maxBitrate = quality.kbps * 1000
        ..maxFramerate = quality.fps
        ..scaleResolutionDownBy = quality.scale
        // An empty one, as the plugin reports it, has the whole change refused.
        ..scalabilityMode = null;
    }
    if (!await v.setParameters(p)) debugPrint('The quality could not be set');
  }

  /// Another monitor, or another number of pictures per second.
  Future<void> _recapture() async {
    if (_video == null || over) return;
    final old = _stream;
    final fresh = await _capture();
    final track = fresh.getVideoTracks().first;
    await _video!.replaceTrack(track);
    for (final t in old?.getVideoTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
      await old!.removeTrack(t);
    }
    await old?.addTrack(track);
    await _tune();
  }

  @override
  void onPeer(RTCPeerConnectionState s) {
    switch (s) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        _lost?.cancel();
        _patience.cancel();
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        input?.releaseAll();
        _lost?.cancel();
        _lost = Timer(const Duration(seconds: 20), () => unawaited(end('lost', tellThem: false)));
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        unawaited(end(phase == Phase.live ? 'lost' : 'noRoute', tellThem: phase != Phase.live));
      default:
    }
  }

  @override
  void onOpen() {
    phase = Phase.live;
    touch();
    unawaited(_tune());
    watchClipboard();
  }

  @override
  void onPointer(Uint8List b) {
    if (!perms.control || !_mayControl || b.length < 8) return;
    final d = b.buffer.asByteData(b.offsetInBytes);
    // Late arrivals would make the mouse jump back.
    final n = d.getUint32(4);
    if (n <= _moved) return;
    _moved = n;
    input?.onMove(d.getUint16(0) / 65535, d.getUint16(2) / 65535);
  }

  int _moved = 0;

  int _translate(int usage) {
    final mac = Platform.isMacOS, theirs = peerOs == 'macos';
    if (!swapCommand || mac == theirs) return usage;
    return switch (usage) { 0x700e0 => 0x700e3, 0x700e4 => 0x700e7, 0x700e3 => 0x700e0, 0x700e7 => 0x700e4, _ => usage };
  }

  @override
  Future<void> onMessage(Map<String, dynamic> m) async {
    final control = perms.control && _mayControl ? input : null;
    switch (m['t']) {
      case 'btn':
        final k = MouseKey.values.elementAtOrNull(m['b'] as int);
        if (control == null || k == null) return;
        _moved = m['n'] as int? ?? _moved;
        control.onMove((m['x'] as num).toDouble(), (m['y'] as num).toDouble());
        control.onButton(k, m['d'] == true);
      case 'wheel':
        control?.wheel((m['x'] as num).toDouble().clamp(-5000, 5000), (m['y'] as num).toDouble().clamp(-5000, 5000));
      case 'key':
        control?.onKey(_translate(m['u'] as int), m['d'] == true);
      case 'up':
        control?.releaseAll();
      case 'text':
        final t = '${m['s']}';
        if (t.length <= 20000) await control?.text(t);
      case 'act':
        switch (m['a']) {
          case 'lock':
            await control?.lock();
          case 'home' || 'back' || 'recents' || 'notifications' when Platform.isAndroid && control != null:
            Native.send('global', {'what': m['a']});
        }
      case 'set':
        final q = Quality.values.elementAtOrNull(m['q'] as int? ?? quality.index) ?? quality;
        final fps = q.fps != quality.fps;
        quality = q;
        final s = screens.where((s) => s.id == m['screen']).firstOrNull;
        final moved = s != null && s.id != screenId;
        if (moved) {
          input?.releaseAll();
          screenId = s.id;
          input?.screen = s;
        }
        if (m['pause'] is bool) paused = m['pause'] as bool;
        if (moved || (fps && !Platform.isAndroid && !Platform.isMacOS)) {
          await _recapture();
        } else {
          await _tune();
        }
        tell({'t': 'screen', 'id': screenId});
        touch();
      case 'ls' || 'mkdir' || 'get' || 'put':
        await _files(m);
    }
  }

  Future<void> _files(Map<String, dynamic> m) async {
    final q = m['q'];
    if (!perms.files) return tell({'t': 'ls.r', 'q': q, 'err': 'notAllowed'});
    try {
      if (Platform.isAndroid && !(await Native.call<bool>('hasStorage') ?? false)) {
        Native.send('askStorage');
        return tell({'t': 'ls.r', 'q': q, 'err': 'storage'});
      }
      switch (m['t']) {
        case 'ls':
          final path = '${m['path']}';
          final l = await listFolder(path);
          // One message holds a quarter of a megabyte.
          for (var i = 0; i == 0 || i < l.length; i += 500) {
            tell({'t': 'ls.r', 'q': q, 'path': path, 'up': parentOf(path), 'sep': Platform.pathSeparator, 'i': [for (final x in l.skip(i).take(500)) x.toJson()], 'more': i + 500 < l.length});
          }
        case 'mkdir':
          await Directory('${m['path']}${Platform.pathSeparator}${safePath('${m['name']}')}').create();
          tell({'t': 'ls.r', 'q': q, 'path': m['path'], 'i': const <Object>[], 'done': true});
        case 'get':
          unawaited(sendFiles(m['j'] as int, [for (final x in m['paths'] as List) '$x']));
        case 'put':
          takeFiles(m['j'] as int, '${m['name']}', '${m['to']}');
          tell({'t': 'ready', 'j': m['j']});
      }
    } on FileSystemException catch (e) {
      tell({'t': 'ls.r', 'q': q, 'err': e.osError?.message ?? e.message});
    } on FormatException {
      tell({'t': 'ls.r', 'q': q, 'err': 'name'});
    }
  }

  void allow(Perms p) {
    perms = p;
    if (!p.control) input?.releaseAll();
    for (final t in _stream?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = p.audio;
    }
    tell({'t': 'perms', ..._perms});
    touch();
  }

  @override
  Future<void> cleanUp() async {
    _patience.cancel();
    _lost?.cancel();
    _control?.cancel();
    await _sub.cancel();
    if (!_known.isCompleted) _known.complete();
    input?.dispose();
    input = null;
    for (final t in _stream?.getTracks() ?? const <MediaStreamTrack>[]) {
      await t.stop();
    }
    await _stream?.dispose();
    _stream = null;
    if (Platform.isAndroid) await Native.call<void>('stopSharing');
  }
}
