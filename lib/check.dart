import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'core/account.dart';
import 'core/files.dart';
import 'core/link.dart';
import 'core/machine.dart';
import 'core/meet.dart';
import 'core/pake.dart';
import 'core/session.dart';
import 'state.dart';

/// Connects this device to itself and tries everything once: `--check=FILE`
/// writes what worked to FILE and ends the app. The builds run this on every
/// system, where nobody sits at the screen.
Future<void> runCheck(String report) async {
  final out = <String, Object?>{};
  Future<void> step(String name, Future<Object?> Function() f) async {
    try {
      out[name] = await f().timeout(const Duration(seconds: 45)) ?? true;
    } catch (e) {
      out[name] = 'FAILED: $e';
    }
    await File(report).writeAsString(const JsonEncoder.withIndent(' ').convert(out));
  }

  Future<void> until(bool Function() f, String what, [int seconds = 30]) async {
    for (var i = 0; !f(); i++) {
      if (i > seconds * 10) throw TimeoutException(what);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  await step('knows this machine', () async {
    // What gives a new installation the same number again.
    final a = await findMachine(), b = await findMachine();
    if (a.isEmpty || a.first.id != b.first.id) throw StateError('nothing found');
    return '${a.length} found';
  });
  await until(() => app.oncePassword.isNotEmpty && app.lanPortOpen > 0, 'start');
  await step('refuses a wrong password', () async {
    try {
      await app.connect('127.0.0.1:${app.lanPortOpen}', password: 'wrong!');
    } on LinkError catch (e) {
      return e.why;
    }
    throw StateError('It was let in');
  });
  await until(() => app.oncePassword.isNotEmpty, 'password');
  final used = app.oncePassword;
  await step('connects', () async {
    await app.connect('127.0.0.1:${app.lanPortOpen}', password: used);
    final c = app.clients.first;
    await until(() => c.phase == Phase.live || c.over, 'live');
    if (c.over) throw StateError('${c.why}');
    return 'screens: ${[for (final s in c.screens) '${s.width}x${s.height}']}, control: ${c.perms.control}';
  });
  await step('takes the one-time password once', () async {
    await until(() => app.oncePassword != used, 'a new password', 10);
    try {
      await app.connect('127.0.0.1:${app.lanPortOpen}', password: used);
    } on LinkError catch (e) {
      return e.why;
    }
    throw StateError('It opened again');
  });
  final c = app.clients.firstOrNull, h = app.hosts.firstOrNull;
  if (c != null && h != null) {
    await step('shows the screen', () async {
      // Received, and drawn.
      await until(() => c.stats.width > 0 && c.stats.fps > 0 && c.renderer.videoWidth > 0, 'picture');
      // Some movement, and time to reach the full size.
      for (var i = 0; i < 60; i++) {
        c.move(0.3 + 0.2 * (i % 20) / 20, 0.4);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      final s = c.stats;
      return '${s.width}x${s.height} ${s.codec}, ${s.fps} fps, ${s.kbps} kbps, ${s.ms} ms';
    });
    await step('moves the mouse', () async {
      if (!c.perms.control) throw StateError('Not allowed here');
      // Not over the picture, which would send the mouse on in circles.
      c.move(0.05, 0.6);
      c.click(2);
      await until(() => ((h.input?.at.$1 ?? 0) - 0.05).abs() < 0.01, 'mouse', 5);
      return '${h.input!.at}';
    });
    final dir = await Directory.systemTemp.createTemp('ingun-check');
    await step('copies files both ways', () async {
      final a = File(p.join(dir.path, 'ไฟล์ทดสอบ.bin')), there = Directory(p.join(dir.path, 'there')), here = Directory(p.join(dir.path, 'here'));
      await a.writeAsBytes([for (var i = 0; i < 20 << 20; i++) (i * 31 + (i >> 9)) & 255]);
      await there.create();
      await here.create();
      final t = Stopwatch()..start();
      Future<void> wait(int n) => until(() => c.jobs.length == n && c.jobs.last.state != JobState.running, 'transfer');
      c.upload([a.path], there.path);
      await wait(1);
      await until(() => h.jobs.isNotEmpty && h.jobs.last.state != JobState.running, 'arrival');
      final l = await c.list(there.path);
      c.download([l.child(l.items.single)], here.path);
      await wait(2);
      Future<Digest> sum(File f) async => sha256.bind(f.openRead()).first;
      final want = await sum(a);
      for (final d in [there, here]) {
        if (await sum(File(p.join(d.path, p.basename(a.path)))) != want) throw StateError('Another file arrived in ${d.path}');
      }
      return '40 MB in ${t.elapsedMilliseconds} ms';
    });
    await dir.delete(recursive: true);
    await step('chats', () async {
      c.say('สวัสดี');
      await until(() => h.chat.any((l) => l.text == 'สวัสดี' && !l.mine), 'message', 5);
      return null;
    });
    await c.end('stopped');
  }
  await step('meets over the internet', () async {
    await until(() => app.meet.online, 'meeting server', 20);
    // A second place at the server, as another device would have.
    final other = Meet(app.config.meet)..start();
    try {
      final t = Stopwatch()..start();
      final key = BigInt.parse(passwordKey((app.oncePassword, app.id)), radix: 16);
      final l = await Link.dial(await CloudWire.open(other, app.id), key);
      final ms = t.elapsedMilliseconds;
      await l.close();
      return '$ms ms';
    } finally {
      other.dispose();
    }
  });
  // Only where the builds ask for it: it uses the real server.
  if (Platform.environment['INGUN_CHECK_ACCOUNT'] == '1') {
    await step('has its number from the register', () async {
      await until(() => app.registered, 'the register');
      return true;
    });
    await step('creates, uses and deletes an account', () async {
      final at = app.config.account!, email = 'check-${randomToken(9).toLowerCase()}@example.com', pw = randomToken();
      await app.enter((at) => Account.signUp(at, email, pw));
      try {
        final x = app.peerFor('9999999999');
        app.editPeer(x, () => x.alias = 'Check');
        if (!await app.sync()) throw StateError('no sync');
        final there = await (await Account.signIn(at, email, pw)).sync(at, 'desk', const []);
        if (!there.any((i) => i.kind == 'device' && i.key == x.id && i.value['alias'] == 'Check')) throw StateError('nothing arrived');
      } finally {
        await app.deleteAccount(pw);
      }
      await Account.signIn(at, email, pw).then<void>((_) => throw StateError('still there'), onError: (Object e) {
        if (e is! LinkError || e.why != 'a.wrong') throw StateError('$e');
      });
      return true;
    });
  }
  out['memory'] = '${ProcessInfo.currentRss >> 20} MB';
  out['done'] = true;
  await File(report).writeAsString(const JsonEncoder.withIndent(' ').convert(out));
  await app.shutDown();
  exit(out.values.any((v) => '$v'.startsWith('FAILED')) ? 1 : 0);
}

/// Controls another device for a moment: `--reach=HOST:PORT --password=WORD
/// --report=FILE --taps=0.5:0.5,0.2:0.9 --type=TEXT`.
Future<void> runReach(List<String> args) async {
  String of(String k) => args.firstWhere((a) => a.startsWith('--$k='), orElse: () => '--$k=').substring(k.length + 3);
  final out = <String, Object?>{};
  var code = 0;
  try {
    while (app.oncePassword.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final c = await app.connect(of('reach'), password: of('password'));
    for (var i = 0; c.phase != Phase.live || c.stats.width == 0 || c.renderer.videoWidth == 0; i++) {
      if (c.over) throw StateError('${c.why}');
      if (i > 900) throw TimeoutException('picture');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    out['control'] = c.perms.control;
    for (final t in of('taps').split(',').where((t) => t.isNotEmpty)) {
      final [x, y] = [for (final n in t.split(':')) double.parse(n)];
      c.move(x, y);
      c.click(0);
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    if (of('type').isNotEmpty) c.typeText(of('type'));
    await Future<void>.delayed(const Duration(seconds: 5));
    final s = c.stats;
    out['picture'] = '${s.width}x${s.height} ${s.codec}, ${s.fps} fps, ${s.kbps} kbps, ${s.ms} ms';
    out['os'] = c.peerOs;
    // Time for a picture of this window.
    await Future<void>.delayed(const Duration(seconds: 5));
    await c.end('stopped');
  } catch (e) {
    out['failed'] = e is LinkError ? e.why : '$e';
    code = 1;
  }
  await File(of('report')).writeAsString(jsonEncode(out));
  await app.shutDown();
  exit(code);
}
