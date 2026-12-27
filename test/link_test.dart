import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ingun_remote/core/lan.dart';
import 'package:ingun_remote/core/link.dart';
import 'package:ingun_remote/core/meet.dart';
import 'package:ingun_remote/core/pake.dart';

/// Two ends of a line in memory. What [spy] returns is what arrives.
class Line implements Wire {
  Line([this.spy]);
  final Map<String, dynamic>? Function(Map<String, dynamic>)? spy;
  final _in = StreamController<Map<String, dynamic>>();
  late Line other;
  static (Line, Line) pair({Map<String, dynamic>? Function(Map<String, dynamic>)? toHost}) {
    final a = Line(toHost), b = Line();
    a.other = b;
    b.other = a;
    return (a, b);
  }

  @override
  Stream<Map<String, dynamic>> get messages => _in.stream;
  @override
  void send(Map<String, Object?> m) {
    var x = jsonDecode(jsonEncode(m)) as Map<String, dynamic>?;
    if (spy != null) x = spy!(x!);
    if (x != null && !other._in.isClosed) other._in.add(x);
  }

  @override
  Future<void> close() async {
    if (!_in.isClosed) unawaited(_in.close());
  }
}

BigInt pw(String s) => BigInt.parse(passwordKey((s, '123456789')), radix: 16);

/// A stand-in for the meeting server.
Future<(HttpServer, List<String>)> meetServer() async {
  final s = await HttpServer.bind('127.0.0.1', 0);
  final seen = <String>[], rooms = <String, Set<WebSocket>>{};
  s.listen((r) async {
    final ws = await WebSocketTransformer.upgrade(r);
    ws.listen((d) {
      seen.add('$d');
      final m = jsonDecode('$d') as Map<String, dynamic>, t = '${m['topic']}';
      if (m['event'] == 'phx_join') (rooms[t] ??= {}).add(ws);
      if (m['event'] == 'phx_leave') rooms[t]?.remove(ws);
      if (m['event'] == 'broadcast') {
        for (final o in rooms[t] ?? const <WebSocket>{}) {
          if (o != ws) o.add(jsonEncode({'topic': t, 'event': 'broadcast', 'payload': m['payload'], 'ref': null}));
        }
      } else {
        ws.add(jsonEncode({'topic': t, 'event': 'phx_reply', 'payload': {'status': 'ok', 'response': <String, Object>{}}, 'ref': m['ref']}));
      }
    }, onDone: () => [for (final x in rooms.values) x.remove(ws)]);
  });
  return (s, seen);
}

void main() {
  test('SPAKE2 matches the example of RFC 9382', () {
    BigInt h(String s) => BigInt.parse(s, radix: 16);
    final w = h('2ee57912099d31560b3a44b1184b9b4866e904c49d12ac5042c97dca461b1a5f');
    final a = Spake2(w, controller: true, secret: h('43dd0fd7215bdcb482879fca3220c6a968e66d70b1356cac18bb26c84a78d729'));
    final b = Spake2(w, controller: false, secret: h('dcb60106f276b02606d8ef0a328c02e4b629f84f89786af5befb0bc75b6e66be'));
    String x(List<int> l) => l.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    expect(x(a.share), '04a56fa807caaa53a4d28dbb9853b9815c61a411118a6fe516a8798434751470f9010153ac33d0d5f2047ffdb1a3e42c9b4e6be662766e1eeb4116988ede5f912c');
    expect(a.shared(b.share), b.shared(a.share));
  });

  test('A share that is no point is refused', () {
    final a = Spake2(noPassword, controller: true);
    final bad = a.share.sublist(0)..[40] ^= 1;
    expect(() => a.shared(bad), throwsFormatException);
    expect(() => a.shared(bad.sublist(0, 10)), throwsFormatException);
  });

  Future<(Link, Link)> meet(Doors doors, BigInt? w, {Guard? guard, void Function()? wrong}) async {
    final (c, h) = Line.pair();
    final host = Completer<Link>();
    Greeter(h, () => doors, guard ?? Guard(), onLink: host.complete, onWrong: wrong ?? () {});
    final link = await Link.dial(c, w, timeout: const Duration(seconds: 2));
    return (link, await host.future);
  }

  test('The right password opens, and messages pass sealed', () async {
    final (c, h) = await meet({Door.ask: noPassword, Door.once: pw('abc'), Door.always: pw('long one')}, pw('long one'));
    expect((c.door, h.door), (Door.always, Door.always));
    expect(c.code, h.code);
    c.send({'a': 1});
    h.send({'b': 2});
    expect((await h.messages.first)['a'], 1);
    expect((await c.messages.first)['b'], 2);
  });

  test('Without a password the person is asked', () async {
    final (c, h) = await meet({Door.ask: noPassword, Door.once: pw('abc')}, null);
    expect((c.door, h.door), (Door.ask, Door.ask));
    expect(c.code, matches(r'^\d{6}$'));
    expect(c.code, h.code);
  });

  test('Wrong passwords fail and then lock', () async {
    final g = Guard();
    var fresh = 0;
    for (var i = 0; i < 5; i++) {
      await expectLater(meet({Door.once: pw('abc')}, pw('abd'), guard: g, wrong: () => fresh++), throwsA(isA<LinkError>().having((e) => e.why, 'why', 'password')));
    }
    expect(fresh, 1);
    await expectLater(meet({Door.once: pw('abc')}, pw('abc'), guard: g), throwsA(isA<LinkError>().having((e) => e.why, 'why', 'locked')));
  });

  test('Closed doors say so', () async {
    await expectLater(meet({}, null), throwsA(isA<LinkError>().having((e) => e.why, 'why', 'off')));
    await expectLater(meet({Door.once: pw('abc')}, null), throwsA(isA<LinkError>().having((e) => e.why, 'why', 'needPassword')));
  });

  test('A changed half, and repeated or changed messages, are refused', () async {
    final (c, h) = Line.pair(toHost: (m) {
      if (m['t'] == 'go') m['p'] = base64.encode(Spake2(noPassword, controller: true).share);
      return m;
    });
    var linked = false;
    Greeter(h, () => {Door.ask: noPassword}, Guard(), onLink: (_) => linked = true, onWrong: () {});
    await expectLater(Link.dial(c, null, timeout: const Duration(seconds: 1)), throwsA(isA<LinkError>()));
    expect(linked, isFalse);

    final a = Keys([1, 2, 3], controller: true), b = Keys([1, 2, 3], controller: false);
    final m = a.seal({'x': 1});
    expect(b.open({...m, 'n': 2}), isNull);
    expect(b.open(m), {'x': 1});
    expect(b.open(m), isNull);
  });

  test('Over the meeting server, which sees no names and no content', () async {
    final (s, seen) = await meetServer();
    final srv = MeetServer('http://127.0.0.1:${s.port}', 'k');
    final host = Meet(srv)..start(), ctl = Meet(srv)..start();
    final got = Completer<Link>();
    final desk = CloudDesk(host, '123456789', (w) => Greeter(w, () => {Door.once: pw('abc')}, Guard(), onLink: got.complete, onWrong: () {}), () => true);
    await host.entered(deskTopic('123456789'));
    expect(await isOnline(ctl, '123456789'), isTrue);
    expect(await isOnline(ctl, '999999999'), isFalse);
    final c = await Link.dial(await CloudWire.open(ctl, '123456789'), pw('abc'));
    final h = await got.future;
    c.send({'secret': 'hello'});
    expect((await h.messages.first)['secret'], 'hello');
    expect(seen.join(), isNot(contains('hello')));
    await c.close();
    await h.close();
    await desk.close();
    host.dispose();
    ctl.dispose();
    await s.close(force: true);
  });

  test('Over the local network', () async {
    final got = Completer<Link>();
    final desk = LanDesk(
        info: () => {'id': '123456789', 'name': 'Office', 'os': 'linux'},
        onCaller: (w) => Greeter(w, () => {Door.ask: noPassword}, Guard(), onLink: got.complete, onWrong: () {}),
        awake: () => true,
        wanted: 0);
    await desk.start();
    final c = await Link.dial(await SocketWire.connect('127.0.0.1', desk.port), null);
    final h = await got.future;
    h.send({'x': 'ไทย' * 5000});
    expect((await c.messages.first)['x'], 'ไทย' * 5000);
    await c.close();
    await desk.close();
  });
}
