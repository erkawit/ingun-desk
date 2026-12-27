import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

import 'link.dart';

/// Both the port that takes connections (TCP) and the one that answers who is
/// here (UDP).
const lanPort = 47820;
const _question = 'ingun-remote?', _answer = 'ingun-remote!';

/// Messages over a TCP connection, one JSON text per line.
class SocketWire implements Wire {
  SocketWire(this._s) {
    _s.setOption(SocketOption.tcpNoDelay, true);
    _sub = _s.listen(_bytes, onDone: _done, onError: (Object _) => _done(), cancelOnError: true);
    // Writing to a line that broke must not end the app.
    unawaited(_s.done.then((_) {}, onError: (Object _) {}));
  }

  final Socket _s;
  late final StreamSubscription<Uint8List> _sub;
  final _in = StreamController<Map<String, dynamic>>();
  var _part = BytesBuilder();
  String get address => _s.remoteAddress.address;

  static Future<SocketWire> connect(String host, int port) async {
    try {
      return SocketWire(await Socket.connect(host, port, timeout: const Duration(seconds: 6)));
    } on SocketException {
      throw const LinkError('noAnswer');
    }
  }

  void _bytes(Uint8List b) {
    var from = 0;
    for (var i = b.indexOf(10); i >= 0; i = b.indexOf(10, from)) {
      _part.add(Uint8List.sublistView(b, from, i));
      from = i + 1;
      final line = _part.takeBytes();
      try {
        final m = jsonDecode(utf8.decode(line));
        if (m is Map<String, dynamic> && !_in.isClosed) _in.add(m);
      } on FormatException {
        return _done();
      }
    }
    _part.add(Uint8List.sublistView(b, from));
    if (_part.length > 1 << 20) _done();
  }

  void _done() {
    _part = BytesBuilder();
    _s.destroy();
    if (!_in.isClosed) unawaited(_in.close());
  }

  @override
  Stream<Map<String, dynamic>> get messages => _in.stream;
  @override
  void send(Map<String, Object?> m) {
    if (_in.isClosed) return;
    try {
      _s.write('${jsonEncode(m)}\n');
    } catch (_) {
      _done();
    }
  }

  @override
  Future<void> close() async {
    if (_in.isClosed) return;
    try {
      await _s.flush().timeout(const Duration(seconds: 1));
    } catch (_) {
      // Already gone.
    }
    await _sub.cancel();
    _done();
  }
}

/// A device seen on the local network.
class LanDevice {
  const LanDevice(this.id, this.name, this.os, this.address, this.port);
  final String id, name, os, address;
  final int port;
}

/// Takes callers from the local network and answers who is here.
class LanDesk {
  LanDesk({required this.info, required this.onCaller, required this.awake, this.wanted = lanPort});
  final int wanted;

  /// This device's id, name and system.
  final Map<String, Object?> Function() info;
  final void Function(Wire) onCaller;
  final bool Function() awake;
  ServerSocket? _tcp;
  RawDatagramSocket? _udp;
  int get port => _tcp?.port ?? 0;
  int _open = 0;

  Future<void> start() async {
    try {
      _tcp = await ServerSocket.bind(InternetAddress.anyIPv4, wanted);
    } on SocketException {
      // Another copy has it; any other port is announced below.
      try {
        _tcp = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      } on SocketException catch (e) {
        debugPrint('lan: $e');
      }
    }
    _tcp?.listen((s) {
      if (!awake() || _open >= 12) return s.destroy();
      _open++;
      unawaited(s.done.then((_) {}, onError: (Object _) {}).whenComplete(() => _open--));
      onCaller(SocketWire(s));
    }, onError: (Object _) {});
    try {
      _udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, wanted, reusePort: !Platform.isWindows && !Platform.isAndroid);
      _udp!.listen((e) {
        final d = e == RawSocketEvent.read ? _udp?.receive() : null;
        if (d == null || !awake() || d.data.length > 200) return;
        final q = utf8.decode(d.data, allowMalformed: true).split(' ');
        if (q.first != _question) return;
        final i = info();
        if (q.length > 1 && q[1] != i['id']) return;
        _udp?.send(utf8.encode('$_answer ${jsonEncode({...i, 'port': port})}'), d.address, d.port);
      }, onError: (Object _) {});
    } on SocketException catch (e) {
      debugPrint('lan: $e');
    }
  }

  Future<void> close() async {
    await _tcp?.close();
    _udp?.close();
  }
}

/// Asks the local network who is there, or for the one device with [id].
Stream<LanDevice> findLan({String? id, Duration time = const Duration(milliseconds: 1500)}) async* {
  RawDatagramSocket s;
  try {
    s = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  } on SocketException {
    return;
  }
  s.broadcastEnabled = true;
  final found = StreamController<LanDevice>();
  final seen = <String>{};
  s.listen((e) {
    final d = e == RawSocketEvent.read ? s.receive() : null;
    if (d == null || d.data.length > 1000) return;
    final t = utf8.decode(d.data, allowMalformed: true);
    if (!t.startsWith('$_answer ')) return;
    try {
      final m = jsonDecode(t.substring(_answer.length + 1)) as Map<String, dynamic>;
      final v = LanDevice('${m['id']}', '${m['name']}', '${m['os']}', d.address.address, m['port'] as int);
      if (seen.add(v.id) && !found.isClosed) found.add(v);
    } catch (_) {
      // Not ours.
    }
  }, onError: (Object _) {});
  final targets = {'255.255.255.255', ...await _broadcasts()};
  void ask() {
    for (final a in targets) {
      try {
        s.send(utf8.encode(id == null ? _question : '$_question $id'), InternetAddress(a), lanPort);
      } on SocketException {
        // An adapter without a network.
      }
    }
  }

  ask();
  final again = Timer(time ~/ 3, ask);
  final end = Timer(time, () => unawaited(found.close()));
  try {
    yield* found.stream;
  } finally {
    again.cancel();
    end.cancel();
    s.close();
  }
}

/// Some systems send 255.255.255.255 to one adapter only. Dart does not tell
/// the size of a network, so the usual one is taken.
Future<Set<String>> _broadcasts() async {
  try {
    final l = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return {
      for (final n in l)
        for (final a in n.addresses)
          if (!a.isLoopback) '${a.address.substring(0, a.address.lastIndexOf('.'))}.255',
    };
  } catch (_) {
    return const {};
  }
}
