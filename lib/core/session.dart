import 'dart:async';
import 'dart:convert';
import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'files.dart';
import 'link.dart';

/// What a controller may do here, besides seeing the screen.
class Perms {
  const Perms({this.control = true, this.clipboard = true, this.files = true, this.audio = true});
  final bool control, clipboard, files, audio;
  Perms copy({bool? control, bool? clipboard, bool? files, bool? audio}) =>
      Perms(control: control ?? this.control, clipboard: clipboard ?? this.clipboard, files: files ?? this.files, audio: audio ?? this.audio);
  Map<String, Object?> toJson() => {'control': control, 'clipboard': clipboard, 'files': files, 'audio': audio};
  static Perms of(Object? j) => j is Map ? Perms(control: j['control'] != false, clipboard: j['clipboard'] != false, files: j['files'] != false, audio: j['audio'] != false) : const Perms();
}

/// How sharp and how smooth the picture is.
enum Quality {
  auto(30, 12000, 1),
  sharp(30, 30000, 1),
  smooth(60, 20000, 1),
  light(15, 1500, 1.5);

  const Quality(this.fps, this.kbps, this.scale);
  final int fps, kbps;

  /// The picture is made this many times smaller.
  final double scale;
}

class ChatLine {
  ChatLine(this.text, {required this.mine}) : at = DateTime.now();
  final String text;
  final bool mine;
  final DateTime at;
}

/// What the other side says about itself, fit to be shown in one line.
String plain(Object? s, int most) {
  final t = '${s ?? ''}'.replaceAll(RegExp(r'[\x00-\x1f\x7f-\x9f\u200b-\u200f\u2028-\u202e\u2060-\u2069]+'), ' ').trim();
  return t.runes.length <= most ? t : '${String.fromCharCodes(t.runes.take(most))}…';
}

enum Phase { waiting, connecting, live, lost, ended }

/// What both ends of a connection share: the peer connection with its three
/// channels, chat, clipboard and files.
abstract class Session extends ChangeNotifier {
  Session(this.link);
  Link link;
  Phase phase = Phase.connecting;

  /// Why it ended, as a text key.
  String? why;
  Perms perms = const Perms();

  /// The other device.
  String peerId = '', peerName = '', peerOs = '';
  RTCPeerConnection? pc;
  RTCDataChannel? ctl, ptr, file;
  final chat = <ChatLine>[];
  int unread = 0;
  final jobs = <FileJob>[];
  int _nextJob = 1;
  final _early = <RTCIceCandidate>[];
  bool _described = false;
  bool _gone = false;
  bool get over => _gone;

  void touch() {
    if (!_gone) notifyListeners();
  }

  // ---- The peer connection

  Future<RTCPeerConnection> openPeer(List<Map<String, dynamic>> ice) async {
    await setUpWebRtc();
    final c = await createPeerConnection({'iceServers': ice, 'sdpSemantics': 'unified-plan', 'bundlePolicy': 'max-bundle'});
    c.onIceCandidate = (i) {
      if (i.candidate != null) link.send({'t': 'ice', 'c': i.candidate, 'm': i.sdpMid, 'i': i.sdpMLineIndex});
    };
    c.onConnectionState = (s) {
      if (pc != c || _gone) return;
      onPeer(s);
    };
    return pc = c;
  }

  void onPeer(RTCPeerConnectionState s);

  Future<void> onIce(Map<String, dynamic> m) async {
    final c = RTCIceCandidate(m['c'] as String?, m['m'] as String?, m['i'] as int?);
    if (!_described) return _early.add(c);
    await pc?.addCandidate(c);
  }

  Future<void> describe(Map<String, dynamic> m) async {
    await pc!.setRemoteDescription(RTCSessionDescription(m['sdp'] as String, m['type'] as String));
    _described = true;
    for (final c in _early) {
      await pc?.addCandidate(c);
    }
    _early.clear();
  }

  Future<void> closePeer() async {
    final c = pc;
    pc = null;
    ctl = ptr = file = null;
    _described = false;
    _early.clear();
    for (final j in jobs) {
      j.finish(JobState.failed, 'lost');
    }
    await c?.close();
    await c?.dispose();
  }

  void useChannel(RTCDataChannel d) {
    switch (d.label) {
      case 'ctl':
        ctl = d;
      case 'ptr':
        ptr = d;
      case 'file':
        file = d;
    }
    d.onMessage = (m) {
      if (_gone) return;
      try {
        switch (d.label) {
          case 'ctl':
            final j = jsonDecode(m.text);
            if (j is Map<String, dynamic>) unawaited(_common(j));
          case 'ptr':
            onPointer(m.binary);
          case 'file':
            _frame(m.binary);
        }
      } catch (e) {
        debugPrint('session ${d.label}: $e');
      }
    };
    d.onDataChannelState = (s) {
      if (s == RTCDataChannelState.RTCDataChannelOpen && d.label == 'ctl') onOpen();
    };
  }

  /// The channel for commands is ready.
  void onOpen();
  void onPointer(Uint8List b) {}

  void tell(Map<String, Object?> m) {
    final c = ctl;
    if (c == null || c.state != RTCDataChannelState.RTCDataChannelOpen) return;
    unawaited(c.send(RTCDataChannelMessage(jsonEncode(m))).catchError((Object e) => debugPrint('tell: $e')));
  }

  Future<void> _common(Map<String, dynamic> m) async {
    switch (m['t']) {
      case 'chat':
        chat.add(ChatLine('${m['text']}', mine: false));
        unread++;
        touch();
      case 'clip':
        final t = m['text'];
        if (perms.clipboard && t is String) {
          _clip = t;
          await Clipboard.setData(ClipboardData(text: t));
        }
      case 'ack':
        final j = jobs.whereType<SendJob>().where((j) => j.id == m['j']).firstOrNull;
        final n = m['n'] as int;
        n < 0 ? j?.finish(JobState.failed, 'refused') : j?.ack(n);
      case 'stop':
        jobs.where((j) => j.id == m['j']).firstOrNull?.cancel();
        touch();
      case 'bye':
        await end('left', tellThem: false);
      default:
        await onMessage(m);
    }
  }

  Future<void> onMessage(Map<String, dynamic> m);

  void say(String text) {
    if (text.trim().isEmpty) return;
    chat.add(ChatLine(text.trim(), mine: true));
    tell({'t': 'chat', 'text': text.trim()});
    touch();
  }

  // ---- Clipboard

  String? _clip;
  Timer? _clipTimer;

  /// Text copied on one side can be pasted on the other.
  void watchClipboard() {
    _clipTimer?.cancel();
    unawaited(() async {
      try {
        // What was copied before the connection stays private.
        _clip = (await Clipboard.getData('text/plain'))?.text;
      } on PlatformException {
        // An empty clipboard.
      }
    }());
    _clipTimer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_lookClipboard()));
  }

  Future<void> _lookClipboard() async {
    if (!perms.clipboard || phase != Phase.live) return;
    try {
      final t = (await Clipboard.getData('text/plain'))?.text;
      if (t == null || t.isEmpty || t == _clip) return;
      _clip = t;
      if (t.length <= 100000) tell({'t': 'clip', 'text': t});
    } on PlatformException {
      // Another program holds the clipboard; next time.
    }
  }

  // ---- Files

  Future<void> _put(Uint8List b) async {
    final f = file;
    if (f == null) throw const FileSystemException('lost');
    await f.send(RTCDataChannelMessage.fromBinary(b));
  }

  /// Files move in thousands of pieces; ten pictures of that a second do.
  DateTime _drawn = DateTime(0);
  void _progress() {
    final now = DateTime.now();
    if (jobs.any((j) => j.state == JobState.running) && now.difference(_drawn).inMilliseconds < 100) return;
    _drawn = now;
    touch();
  }

  /// Asking takes longer than sending a piece, so not every time.
  int _sent = 0;
  Future<void> _room() async {
    if (++_sent % 16 != 0) return;
    while (file != null && await file!.getBufferedAmount() > 4 << 20) {
      await Future<void>.delayed(const Duration(milliseconds: 4));
    }
  }

  /// The controller counts up, the host down, so that they never meet.
  int newJob() => _nextJob++;

  Future<void> sendFiles(int id, List<String> paths) async {
    final j = SendJob(id, paths.map((x) => x.split(RegExp(r'[/\\]')).last).join(', '), _progress, paths, _put, _room);
    jobs.add(j);
    touch();
    await j.run();
  }

  TakeJob takeFiles(int id, String name, String folder) {
    final j = TakeJob(id, name, _progress, folder, (n) => tell({'t': 'ack', 'j': id, 'n': n}));
    jobs.add(j);
    touch();
    return j;
  }

  void stopJob(FileJob j) {
    j.cancel();
    tell({'t': 'stop', 'j': j.id});
    touch();
  }

  void _frame(Uint8List b) {
    if (b.length < 5) return;
    final id = b.buffer.asByteData(b.offsetInBytes).getUint32(1);
    jobs.whereType<TakeJob>().where((j) => j.id == id).firstOrNull?.frame(b);
  }

  // ---- The end

  Future<void> end(String reason, {bool tellThem = true}) async {
    if (_gone) return;
    if (tellThem) {
      tell({'t': 'bye'});
      link.send({'t': 'bye', 'why': reason});
      // Let it leave.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (_gone) return;
    }
    phase = Phase.ended;
    why = reason;
    notifyListeners();
    _gone = true;
    _clipTimer?.cancel();
    await cleanUp();
    await closePeer();
    await link.close();
  }

  Future<void> cleanUp() async {}
}

bool _setUp = false;

final class _SampleSpec extends Struct {
  @Int32()
  external int format;
  @Uint32()
  external int rate;
  @Uint8()
  external int channels;
}

typedef _PaNew = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Int32, Pointer<Void>, Pointer<Utf8>, Pointer<_SampleSpec>, Pointer<Void>, Pointer<Void>, Pointer<Void>);
typedef _PaNewDart = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, int, Pointer<Void>, Pointer<Utf8>, Pointer<_SampleSpec>, Pointer<Void>, Pointer<Void>, Pointer<Void>);

/// Asks PulseAudio, or PipeWire in its place, for a stream. This also starts
/// it on systems that do so on demand.
bool _soundWorks() {
  try {
    DynamicLibrary.open('libasound.so.2');
    final pa = DynamicLibrary.open('libpulse-simple.so.0');
    return using((a) {
      final name = 'IngUn Desk'.toNativeUtf8(allocator: a);
      final spec = a<_SampleSpec>()
        ..ref.format = 3 // 16 bits, little-endian
        ..ref.rate = 48000
        ..ref.channels = 2;
      const playback = 1;
      final s = pa.lookupFunction<_PaNew, _PaNewDart>('pa_simple_new')(nullptr, name, playback, nullptr, name, spec, nullptr, nullptr, nullptr);
      if (s == nullptr) return false;
      pa.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('pa_simple_free')(s);
      return true;
    });
  } on ArgumentError {
    return false;
  }
}

/// Before anything else of WebRTC, as each of its calls starts it.
Future<void> setUpWebRtc() async {
  if (_setUp) return;
  if (Platform.isLinux) {
    // WebRTC ends the whole program where it finds no sound system.
    if (!await Isolate.run(_soundWorks)) throw const LinkError('noSound');
  }
  _setUp = true;
  await WebRTC.initialize(options: {
    'logSeverity': ?Platform.environment['INGUN_DESK_LOG'],
    // Show each picture at once instead of evening out the network.
    'zeroPlayoutDelay': true,
    // Fewer trips back and forth before the first picture.
    'enableWARP': true,
    if (Platform.isAndroid) 'androidAudioConfiguration': AndroidAudioConfiguration.media.toMap(),
  });
}
