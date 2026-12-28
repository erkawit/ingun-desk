import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ingun_desk/core/account.dart';
import 'package:ingun_desk/core/config.dart';
import 'package:ingun_desk/core/link.dart';
import 'package:ingun_desk/core/machine.dart';
import 'package:ingun_desk/state.dart';

/// Tables as Windows hands them over: eight bytes, then the structures.
Uint8List tables(List<int> uuid, {String system = 'PF1', String board = 'L1'}) => Uint8List.fromList([
      ...List.filled(8, 0),
      ...[0, 24, 0, 0, ...List.filled(20, 0), 0, 0], // the BIOS, without words
      ...[1, 27, 1, 0, 1, 2, 3, 4, ...uuid, 6, 0, 0, ...utf8.encode('Maker\u0000Model\u0000v1\u0000$system\u0000'), 0],
      ...[2, 8, 2, 0, 1, 0, 0, 2, ...utf8.encode('Maker\u0000$board\u0000'), 0],
      ...[127, 4, 3, 0, 0, 0],
    ]);

Peer peer(String id, {String alias = '', bool favorite = false, int last = 0, int changed = 0}) => Peer(id, name: 'PC $id', os: 'windows', alias: alias, favorite: favorite, last: last, changed: changed);

AppState device(String id) => AppState('/nowhere')
  ..id = id
  ..name = 'Device $id'
  ..account = Account('me@example.com', 'r');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('the number of a device', () {
    test('has ten digits and is the same after every installation', () {
      final a = Machine('4C4C4544-0051-3510-8052-B4C04F4E3732'), again = Machine('4c4c4544-0051-3510-8052-b4c04f4e3732\n');
      expect(a.id, matches(r'^[1-9]\d{9}$'));
      expect(again.id, a.id);
      expect(again.proof, a.proof);
      expect(Machine('4C4C4544-0051-3510-8052-B4C04F4E3733').id, isNot(a.id));
      expect({a.mark, a.proof.substring(0, 32)}, hasLength(2));
    });
    test('is shown and read in groups of 3, 3 and 4', () {
      expect(spaced('2256574536'), '225 657 4536');
      expect([for (final n in ['22', '2256', '225657', '2256574']) spaced(n)], ['22', '225 6', '225 657', '225 657 4']);
      expect(readTarget('225 657 4536')?.id, '2256574536');
      expect(readTarget('225 657 453'), null);
      expect(readTarget('192.168.1.7')?.host, '192.168.1.7');
    });
    test('comes from the board on Windows', () {
      final uuid = List.generate(16, (i) => i * 7 + 1), a = boardNumber(tables(uuid));
      expect(a, contains('|PF1|L1'));
      expect(boardNumber(tables(uuid, board: 'L2')), isNot(a));
      expect(boardNumber(tables(List.filled(16, 255))), null);
      expect(boardNumber(tables([0, 2, 0, 3, 0, 4, 0, 5, 0, 6, 0, 7, 0, 8, 0, 9])), null);
      expect(boardNumber(Uint8List(0)), null);
      expect(boardNumber(tables(uuid).sublist(0, 50)), null);
    });
  });

  group('the account', () {
    test('brings favorites and history to another device', () {
      final a = device('1111111111'), b = device('2222222222');
      a.peers.addAll([peer('3333333333', alias: 'Office', favorite: true, last: 50, changed: 60), peer('4444444444', last: 70)..key = 'secret']);
      expect(jsonEncode(a.items()), isNot(contains('secret')));
      b.takeItems(a.items());
      expect([for (final x in b.peers) x.id], ['4444444444', '3333333333']);
      expect(b.peers.last.alias, 'Office');
      expect(b.peers.last.favorite, true);
      expect([for (final x in b.mine) x.name], ['Device 1111111111']);
      expect(a.mine, isEmpty);
    });
    test('keeps the newer change, and a favorite through a new visit', () {
      final a = device('1111111111');
      a.peers.add(peer('3333333333', alias: 'New', favorite: true, last: 50, changed: 60));
      a.takeItems(const [Item('device', '3333333333', {'alias': 'Old', 'favorite': false}, 40), Item('visit', '3333333333', {'name': 'Renamed', 'os': 'linux'}, 90)]);
      final x = a.peers.single;
      expect((x.alias, x.favorite, x.name, x.last), ('New', true, 'Renamed', 90));
    });
    test('forgets what was removed elsewhere, unless it was used since', () {
      final a = device('1111111111')..peers.addAll([peer('3333333333', last: 50), peer('4444444444', last: 99)]);
      final b = device('2222222222')..removed.addAll({'3333333333': 80, '4444444444': 80});
      a.takeItems(b.items());
      expect([for (final x in a.peers) x.id], ['4444444444']);
      // What the account still had does not bring it back here.
      b.takeItems(const [Item('visit', '3333333333', {'name': 'x'}, 50)]);
      expect(b.peers, isEmpty);
    });
    test('leaves other things in the account alone', () {
      final a = device('1111111111')..takeItems(const [Item('future', '3333333333', {}, 5), Item('visit', 'not a number', {}, 5)]);
      expect(a.peers, isEmpty);
    });
    test('renews its key once for all who wait, and keeps the new one', () async {
      var renewed = 0, saved = 0;
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((q) async {
        final body = jsonDecode(await utf8.decodeStream(q)) as Map<String, dynamic>;
        Object? answer = const <Object>[];
        if (q.uri.path == '/auth/v1/token') {
          if (body['refresh_token'] != 'r$renewed') {
            q.response.statusCode = 400;
            answer = {'error_code': 'refresh_token_not_found'};
          } else {
            renewed++;
            answer = {'access_token': 'a$renewed', 'refresh_token': 'r$renewed', 'expires_in': 3600};
          }
        } else if (q.headers.value('authorization') != 'Bearer a1') {
          q.response.statusCode = 401;
        }
        q.response.write(jsonEncode(answer));
        await q.response.close();
      });
      final at = AccountServer('http://127.0.0.1:${s.port}', 'k');
      await HttpOverrides.runZoned(() async {
        final a = Account('me@example.com', 'r0')..onKey = () => saved++;
        await Future.wait([a.sync(at, 'desk', const []), a.sync(at, 'desk', const [])]);
        expect((renewed, saved, a.toJson()['refresh']), (1, 1, 'r1'));
        await expectLater(Account('me@example.com', 'old').sync(at, 'desk', const []), throwsA(isA<LinkError>().having((e) => e.why, 'why', 'a.again')));
        await s.close(force: true);
        await expectLater(Account('me@example.com', 'r1').sync(at, 'desk', const []), throwsA(isA<LinkError>().having((e) => e.why, 'why', 'a.offline')));
      }, createHttpClient: (_) => _real());
    });
    test('travels with the settings of the website', () {
      final c = Config.of({'url': 'https://a.b', 'key': 'k', 'ice': const <Object>[], 'account': {'url': 'https://c.d', 'key': 'x', 'mail': true}})!;
      expect(Config.of(c.toJson())!.account!.toJson(), {'url': 'https://c.d', 'key': 'x', 'mail': true});
    });
  });
}

/// The test's own client answers 400 to everything.
HttpClient _real() => HttpOverrides.runWithHttpOverrides(HttpClient.new, _Plain());

class _Plain extends HttpOverrides {}
