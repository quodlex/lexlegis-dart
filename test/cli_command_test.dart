import 'dart:convert';

import 'package:test/test.dart';

import 'project.dart';

void main() {
  group('usage', () {
    test('an unknown or repeated option gives exit 2, the usage and no law run',
        () async {
      final p =
          Project({'laws/a_test.dart': law(aPasses, given: touchesMarker)});
      for (final args in [
        ['--nope=1'],
        ['--law=a', '--law=b'],
        ['--json=a', '--json=b'],
        ['--law='],
        ['--law'],
        ['x'],
        ['--'],
        ['--help'],
      ]) {
        final r = await p.run(args);
        expect(r.code, 2, reason: '$args');
        expect(r.out, '', reason: '$args');
        expect(r.err, startsWith('lexlegis: '), reason: '$args');
        expect(
            r.err,
            contains(
                'usage: lexlegis [--json=<file>] [--law=<name>] [--timeout=<seconds>]'));
      }
      expect(p.read('ran.txt'), isNull);
    });
  });

  group('laws', () {
    test('a passing law gives exit 0, the text report and the JSON report',
        () async {
      final p = Project({'laws/a_test.dart': law(aPasses)});
      final r = await p.run([]);
      expect(r.code, 0, reason: r.err);
      expect(r.out, '''
PASSED a_passes, seed 1, 500 runs

1 law: 1 passed, 0 failed. No failure was found. Exit 0.
''');
      expect(r.err, '');
    });

    test(
        'a failing law gives exit 1 with the shrunk steps, the replay line and the JSON',
        () async {
      final p = Project({'laws/a_test.dart': aFails()});
      final r = await p.run(['--json=r.json']);
      expect(r.code, 1, reason: r.err);
      expect(r.out, startsWith('FAILED a_fails (check), seed 1, '));
      expect(r.out,
          contains('\n  n is 3\n  1. bump()\n  2. bump()\n  3. bump()\n'));
      expect(
          r.out,
          contains(
              '\n  replay: LEXLEGIS_SEED=1 dart run lexlegis --law=a_fails\n'));
      expect(r.out, endsWith('1 law: 0 passed, 1 failed. Exit 1.\n'));
      expect(r.err, '');
      final json = jsonDecode(p.read('r.json')!) as Map<String, Object?>;
      expect(json['spec'], '0.1');
      final l = (json['laws'] as List<Object?>).single as Map<String, Object?>;
      expect(l['name'], 'a_fails');
      expect(l['status'], 'failed');
      expect(l['reason'], 'check');
      expect(l['message'], 'n is 3');
      expect(l['seed'], 1);
      expect((l['steps'] as List<Object?>).length, 3);
      expect(l.keys.toList(),
          ['name', 'status', 'reason', 'message', 'seed', 'runs', 'steps']);
      // The same seed gives the same steps and the same output.
      final again = await p.run(['--json=r2.json']);
      expect(again.out, r.out);
      expect(p.read('r2.json'), p.read('r.json'));
    });

    test('a passing run writes the JSON of a passed law', () async {
      final p = Project({'laws/a_test.dart': law(aPasses)});
      final r = await p.run(['--json=r.json']);
      expect(r.code, 0, reason: r.err);
      expect(p.read('r.json'), '''
{
  "spec": "0.1",
  "laws": [
    {
      "name": "a_passes",
      "status": "passed",
      "seed": 1,
      "runs": 500
    }
  ]
}
''');
    });

    test(
        '--law runs one law, and the report and the exit code cover only that law',
        () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses, given: touchesMarker),
        'laws/sub/b_test.dart': aFails(name: 'BFails'),
      });
      final all = await p.run([]);
      expect(all.code, 1);
      final one = await p.run(['--law=a_passes', '--json=r.json']);
      expect(one.code, 0, reason: one.err);
      expect(one.out, contains('PASSED a_passes'));
      expect(one.out, isNot(contains('b_fails')));
      expect(one.out, contains('1 law: 1 passed'));
      expect(p.read('r.json'), isNot(contains('b_fails')));
      final other = await p.run(['--law=b_fails']);
      expect(other.code, 1);
      expect(other.out, isNot(contains('a_passes')));
    });

    test('an unknown --law gives exit 2 and lists the known laws', () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses),
        'laws/b_test.dart': aFails(name: 'BFails'),
      });
      final r = await p.run(['--law=nope', '--json=r.json']);
      expect(r.code, 2);
      expect(
          r.err,
          contains(
              'lexlegis: --law=nope matches no law. Known laws: a_passes, b_fails'));
      expect(p.read('r.json'), isNull);
    });

    test(
        'a law that did not run gives exit 2, keeps the failure in the text and writes no JSON',
        () async {
      final p = Project({
        'laws/a_test.dart': aFails(name: 'AFails'),
        'laws/b_test.dart': law('BBroken', actions: '[]'),
      });
      p.write('r.json', '{"spec":"0.1","laws":[]}');
      final r = await p.run(['--json=r.json']);
      expect(r.code, 2);
      expect(r.out, contains('FAILED a_fails (check), seed 1, '));
      expect(r.out, contains('DID NOT RUN b_broken'));
      expect(r.out, contains('Exit 2.'));
      expect(
          r.err,
          contains(
              'lexlegis: law b_broken did not run: lexlegis: configuration error: law b_broken, actions(): it returned no action'));
      // The earlier report is removed before the laws run, and no new report is written.
      expect(p.read('r.json'), isNull);
    });

    test('an invalid LEXLEGIS_SEED gives exit 2', () async {
      final p = Project({'laws/a_test.dart': law(aPasses)});
      final r = await p.run(['--json=r.json'], env: {'LEXLEGIS_SEED': '-1'});
      expect(r.code, 2);
      expect(r.err, contains('LEXLEGIS_SEED is "-1"'));
      expect(p.read('r.json'), isNull);
    });

    test('a hook failure gives exit 2, and afterRun still ran', () async {
      final p = Project({
        'laws/a_test.dart': law(
          'Hooked',
          hooks: '''
@override
  void beforeRun() => throw StateError('no database');
  @override
  void afterRun() => File('after.txt').writeAsStringSync('ran');''',
        ),
      });
      final r = await p.run(['--json=r.json']);
      expect(r.code, 2);
      expect(
          r.err,
          contains(
              'lexlegis: hook failure: law hooked, beforeRun, run 1: StateError: Bad state: no database'));
      expect(p.read('after.txt'), 'ran');
      expect(p.read('r.json'), isNull);
    });
  });

  group('discovery', () {
    test('no law file gives exit 2 and writes no JSON', () async {
      final p = Project({'laws/notes.txt': 'x'});
      p.write('r.json', '{"spec":"0.1","laws":[]}');
      final r = await p.run(['--json=r.json']);
      expect(r.code, 2);
      expect(r.err, contains('lexlegis: no law file in laws/'));
      expect(r.out, '');
      expect(p.read('r.json'), isNull);
    });

    test('a project with no laws directory gives exit 2', () async {
      final r = await Project({}).run([]);
      expect(r.code, 2);
      expect(r.err, contains('no law file in laws/'));
    });

    test('a test that is not a law gives exit 2', () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses),
        'laws/other_test.dart':
            "import 'package:test/test.dart';\nvoid main() { test('plain', () {}); }\n",
      });
      final r = await p.run([]);
      expect(r.code, 2);
      expect(
          r.err,
          contains(
              'test plain in laws/other_test.dart passed and has no record'));
    });

    test('a law file that does not load gives exit 2 with the runner error',
        () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses),
        'laws/bad_test.dart': 'void main() { this is not dart }\n',
      });
      final r = await p.run([]);
      expect(r.code, 2);
      expect(r.err, contains('the law file laws/bad_test.dart failed to load'));
    });

    test('a law file with no lawTest call gives exit 2', () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses),
        'laws/empty_test.dart': 'void main() {}\n',
      });
      final r = await p.run([]);
      expect(r.code, 2);
      expect(
          r.err,
          contains(
              'the law file laws/empty_test.dart has no test that the runner reported'));
    });

    test('a skipped law gives exit 2', () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses),
        'laws/s_test.dart':
            "import 'package:test/test.dart';\nvoid main() { test('s', () {}, skip: true); }\n",
      });
      final r = await p.run([]);
      expect(r.code, 2);
      expect(r.err, contains('was skipped'));
    });

    test('two laws with one name give exit 2', () async {
      final p = Project({
        'laws/a_test.dart': law(aPasses),
        'laws/b_test.dart': law(aPasses),
      });
      final r = await p.run([]);
      expect(r.code, 2);
      expect(r.err, contains('law a_passes has 2 lawTest calls'));
      expect(r.out, isNot(contains('PASSED a_passes')));
    });

    test(
        'two laws with one name, one failed, keep the failure and its seed in the text',
        () async {
      final p = Project({
        'laws/a_test.dart': law('AFails'),
        'laws/b_test.dart': aFails(),
      });
      final r = await p.run(['--json=r.json']);
      expect(r.code, 2);
      expect(r.err, contains('law a_fails has 2 lawTest calls'));
      expect(r.out, startsWith('FAILED a_fails (check), seed 1, '));
      expect(r.out, contains('\n  n is 3\n'));
      expect(r.out, isNot(contains('PASSED')));
      expect(r.out, contains('Exit 2.'));
      expect(p.read('r.json'), isNull);
    });
  });

  group('--json path', () {
    test(
        'a file that is not a lexlegis report stays, no law runs and the exit code is 2',
        () async {
      final p =
          Project({'laws/a_test.dart': law(aPasses, given: touchesMarker)});
      p.write('r.json', 'keep me');
      final r = await p.run(['--json=r.json']);
      expect(r.code, 2);
      expect(r.err, contains('holds something that is not a lexlegis report'));
      expect(p.read('r.json'), 'keep me');
      expect(p.read('ran.txt'), isNull);
      expect(r.out, '');
    });

    test('an earlier lexlegis report is replaced', () async {
      final p = Project({'laws/a_test.dart': law(aPasses)});
      p.write('r.json', '{"spec":"0.1","laws":[{"name":"old"}]}');
      final r = await p.run(['--json=r.json']);
      expect(r.code, 0, reason: r.err);
      expect(p.read('r.json'), contains('a_passes'));
      expect(p.read('r.json'), isNot(contains('old')));
    });

    test('a missing directory gives exit 2 and no law runs', () async {
      final p =
          Project({'laws/a_test.dart': law(aPasses, given: touchesMarker)});
      final r = await p.run(['--json=nope/r.json']);
      expect(r.code, 2);
      expect(r.err, contains('nope/r.json'));
      expect(p.read('ran.txt'), isNull);
    });
  });
}
