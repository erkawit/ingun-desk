import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ingun_desk/core/host.dart';
import 'package:ingun_desk/core/link.dart';
import 'package:ingun_desk/core/pake.dart';
import 'package:ingun_desk/core/session.dart';
import 'package:ingun_desk/state.dart';

import 'link_test.dart' show Line;

/// Who gets in at this device, and to what.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ingun');
    app = AppState(dir.path)
      ..id = '1234567890'
      ..name = 'Host';
    await app.freshPassword();
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Link> dial(String? password) {
    final (c, h) = Line.pair();
    app.caller(h);
    return Link.dial(c, password == null ? null : BigInt.parse(passwordKey((password, app.id)), radix: 16));
  }

  Future<HostSession> asked() async {
    while (app.asking.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return app.asking.first;
  }

  test('Who was let in for files alone does not come back to the screen', () async {
    final a = await dial(null);
    final yes = a.messages.firstWhere((m) => m['t'] == 'yes');
    a.send({'t': 'me', 'id': '2222222222', 'name': 'Guest', 'os': 'linux', 'files': true});
    final h = await asked();
    // A second story, after the person read the first.
    a.send({'t': 'me', 'id': '3333333333', 'name': 'Bank', 'os': 'linux', 'files': false});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect((h.peerName, h.filesOnly, h.perms.control), ('Guest', true, false));
    // No screen can be shown in a test, so the connection breaks right after.
    unawaited(h.accept());
    final pass = (await yes)['back'] as String;
    while (!h.over) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final b = await dial(pass);
    expect(b.door, Door.back);
    final bye = b.messages.firstWhere((m) => m['t'] == 'bye' || m['t'] == 'yes');
    b.send({'t': 'me', 'id': '2222222222', 'name': 'Guest', 'os': 'linux', 'files': false});
    expect((await bye)['why'], 'denied');
    // And that was the end of the pass.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await expectLater(dial(pass), throwsA(isA<LinkError>()));
  });

  test('Who comes back may do what the person allowed before, and nothing more', () async {
    final a = await dial(null);
    final yes = a.messages.firstWhere((m) => m['t'] == 'yes');
    a.send({'t': 'me', 'id': '2222222222', 'name': 'Guest', 'os': 'linux', 'files': true});
    final h = await asked();
    h.perms = const Perms(control: false, clipboard: false, files: false, audio: false);
    unawaited(h.accept());
    final pass = (await yes)['back'] as String;
    while (!h.over) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    final b = await dial(pass);
    final again = b.messages.firstWhere((m) => m['t'] == 'yes');
    b.send({'t': 'me', 'id': '2222222222', 'name': 'Guest', 'os': 'linux', 'files': true});
    expect(((await again)['perms'] as Map)['files'], false);
  });

  test('The one-time password opens once', () async {
    final once = app.oncePassword;
    await dial(once);
    while (app.oncePassword == once) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await expectLater(dial(once), throwsA(isA<LinkError>()));
  });

  test('A lesser password does not help to go on guessing', () {
    final g = Guard();
    for (var i = 0; i < 4; i++) {
      g.wrong();
    }
    expect(g.wrong(), true);
    expect(g.locked, true);
  });

  test('Easy passwords are refused', () {
    for (final s in ['12345678', 'password1', 'P@ssw0rd!', '0812345678', '25121990', 'aaaaaaaa', 'abcd1234', 'qwerty123', 'ingundesk']) {
      expect(easyPassword(s), true, reason: s);
    }
    for (final s in ['maew kin pla 9', 'รักแมวสามสี', 'k7Tq-92xa', 'blueTiger42']) {
      expect(easyPassword(s), false, reason: s);
    }
  });

  test('Names are shown in one short line', () {
    expect(plain('A\nB\u202e${'x' * 100}', 10), 'A B xxxxxx…');
    expect(jsonEncode(plain(null, 5)), '""');
  });
}
