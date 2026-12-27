import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ingun_remote/core/files.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory t;
  setUp(() => t = Directory.systemTemp.createTempSync('remote'));
  tearDown(() => t.deleteSync(recursive: true));

  Future<(SendJob, TakeJob)> move(List<String> paths, String to, {bool stop = false}) async {
    late SendJob s;
    late TakeJob r;
    r = TakeJob(7, 'x', () {}, to, (n) => n < 0 ? s.cancel() : s.ack(n));
    s = SendJob(7, 'x', () {}, paths, (b) async {
      r.frame(b);
      if (stop && b[0] == Frame.data) {
        s.cancel();
        r.cancel();
      }
    }, () async {});
    await s.run();
    await r.settled;
    return (s, r);
  }

  test('Folders arrive whole, and never replace what is there', () async {
    final from = Directory(p.join(t.path, 'a', 'ทริป'))..createSync(recursive: true);
    final big = Uint8List.fromList(List.generate(30 << 20, (i) => i * 7 & 255));
    File(p.join(from.path, 'big.bin')).writeAsBytesSync(big);
    File(p.join(from.path, 'empty')).createSync();
    Directory(p.join(from.path, 'sub', 'leer')).createSync(recursive: true);
    final to = Directory(p.join(t.path, 'b'))..createSync();
    for (final name in ['ทริป', 'ทริป (2)']) {
      final (s, r) = await move([from.path], to.path);
      expect((s.state, r.state), (JobState.done, JobState.done));
      expect((r.files, r.total, r.moved), (2, big.length, big.length));
      expect(File(p.join(to.path, name, 'big.bin')).readAsBytesSync(), big);
      expect(File(p.join(to.path, name, 'empty')).lengthSync(), 0);
      expect(Directory(p.join(to.path, name, 'sub', 'leer')).existsSync(), isTrue);
    }
  });

  test('A stopped transfer leaves no halves', () async {
    final f = File(p.join(t.path, 'f'))..writeAsBytesSync(List.filled(1 << 20, Random().nextInt(256)));
    final to = Directory(p.join(t.path, 'b'))..createSync();
    final (_, r) = await move([f.path], to.path, stop: true);
    await r.settled;
    expect(r.state, JobState.cancelled);
    expect(to.listSync(), isEmpty);
  });

  test('Names from the other side stay in the folder', () {
    expect(safePath('../../etc/passwd'), p.join('etc', 'passwd'));
    expect(safePath(r'..\..\C:\x'), endsWith('x'));
    expect(safePath('/abs'), 'abs');
    expect(() => safePath('../..'), throwsFormatException);
  });

  test('A missing file is reported', () async {
    final (s, r) = await move([p.join(t.path, 'no')], t.path);
    expect((s.state, r.state), (JobState.failed, JobState.failed));
  });
}
