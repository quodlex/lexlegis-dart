import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:lexlegis/src/cli/runner.dart';
import 'package:test/test.dart';

import 'project.dart';

/// A law whose action never ends. Its setup writes `started.txt` and the report directory of the command to `dir.txt`.
String hangs({String name = 'Hangs', String before = ''}) => law(
      name,
      given: '''
$before
    File('dir.txt').writeAsStringSync(Platform.environment['LEXLEGIS_REPORT_DIR']!);
    File('started.txt').writeAsStringSync('x');''',
      actions:
          "[action('wait', {}, (a) => Future<void>.delayed(const Duration(days: 1)))]",
    );

/// Waits until the law has started, so that the test sends its signal while the law runs.
Future<void> started(Project p) async {
  for (var i = 0; i < 1200; i++) {
    if (p.read('started.txt') != null) return;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  fail('the law did not start');
}

bool dirExists(Project p) => Directory(p.read('dir.txt')!).existsSync();

const limit = Timeout(Duration(minutes: 2));

void main() {
  group('--timeout', () {
    test(
        'a law that never ends gives exit 2 at the limit, a text report, no JSON and no temporary directory',
        () async {
      final p = Project({'laws/a_test.dart': hangs()});
      final r = await p.run(['--timeout=15', '--json=r.json']);
      expect(r.code, 2, reason: r.err);
      expect(r.err,
          contains('lexlegis: the time limit of 15 seconds ended the run'));
      expect(r.out, contains('DID NOT RUN hangs, seed 1'));
      expect(r.out, contains('Exit 2.'));
      expect(p.read('r.json'), isNull);
      expect(dirExists(p), isFalse);
    }, timeout: limit);

    test('a limit that is not reached changes nothing, and 0 means no limit',
        () async {
      final p = Project({'laws/a_test.dart': law(aPasses)});
      for (final t in ['60', '0']) {
        final r = await p.run(['--timeout=$t']);
        expect(r.code, 0, reason: r.err);
        expect(r.err, '');
      }
    }, timeout: limit);
  });

  group('signals', () {
    for (final s in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
      test(
          'the first $s stops the run: exit 2, the text report keeps an earlier failure, no temporary directory',
          () async {
        final p = Project({
          'laws/a_test.dart': aFails(name: 'AFails'),
          'laws/b_test.dart': hangs(),
        });
        final c = StreamController<ProcessSignal>();
        addTearDown(c.close);
        final run = p.run(['--json=r.json'], signals: c.stream);
        await started(p);
        c.add(s);
        final r = await run;
        expect(r.code, 2, reason: r.err);
        expect(r.err, contains('the command received $s and stopped the run'));
        expect(r.out, contains('FAILED a_fails (check), seed 1, '));
        expect(r.out, contains('DID NOT RUN hangs, seed 1'));
        expect(p.read('r.json'), isNull);
        expect(dirExists(p), isFalse);
      }, timeout: limit);
    }

    test(
        'a second signal after 500 ms kills the child at once: exit 2, no report, no temporary directory',
        () async {
      // The law ignores SIGTERM, so only the second signal ends the run before the grace period.
      final p = Project({
        'laws/a_test.dart':
            hangs(before: 'ProcessSignal.sigterm.watch().listen((_) {});'),
      });
      final c = StreamController<ProcessSignal>();
      addTearDown(c.close);
      final run = p.run([], signals: c.stream);
      await started(p);
      c.add(ProcessSignal.sigterm);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      c.add(ProcessSignal.sigterm);
      final r = await run;
      expect(r.code, 2, reason: r.err);
      expect(r.out, '');
      expect(dirExists(p), isFalse);
    }, timeout: limit);

    test('a child that ignores SIGTERM gets SIGKILL after the grace period',
        () async {
      final p = Project({
        'laws/a_test.dart':
            hangs(before: 'ProcessSignal.sigterm.watch().listen((_) {});'),
        'empty.yaml': '',
      });
      Directory('${p.dir.path}/report').createSync();
      final c = StreamController<ProcessSignal>();
      addTearDown(c.close);
      final run = runDartTest(
        ['${p.dir.path}/laws/a_test.dart'],
        p.dir.path,
        {
          ...Platform.environment,
          'LEXLEGIS_REPORT_DIR': '${p.dir.path}/report',
          'LEXLEGIS_SEED': '1',
        },
        '${p.dir.path}/empty.yaml',
        signals: c.stream,
        grace: const Duration(seconds: 1),
      );
      await started(p);
      final clock = Stopwatch()..start();
      c.add(ProcessSignal.sigterm);
      final r = await run;
      expect(clock.elapsed, greaterThanOrEqualTo(const Duration(seconds: 1)));
      expect(r.exitCode, -9, reason: 'a child that SIGKILL ended');
      expect(r.forced, isFalse);
      expect(r.stopped, contains('SIGTERM'));
    }, timeout: limit);

    for (final s in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
      test('the real command process ends with exit 2 and a report on $s',
          () async {
        final p = Project({'laws/a_test.dart': hangs()});
        final proc = await p.start(['--json=r.json']);
        final out = proc.stdout.transform(utf8.decoder).join();
        final err = proc.stderr.transform(utf8.decoder).join();
        await started(p);
        proc.kill(s);
        expect(await proc.exitCode, 2, reason: await err);
        expect(await out, contains('DID NOT RUN hangs, seed 1'));
        expect(await err, contains('received $s'));
        expect(p.read('r.json'), isNull);
        expect(dirExists(p), isFalse);
      }, timeout: limit);
    }
  });
}
