import 'package:lexlegis/src/cli/decide.dart';
import 'package:lexlegis/src/record.dart';
import 'package:test/test.dart';

const cwd = '/p';
const fa = '/p/laws/a_test.dart';
const fb = '/p/laws/b_test.dart';

LawRecord passed(String n) => LawRecord(n, 'passed', seed: '1', runs: 500);
LawRecord failed(String n) => LawRecord(
      n,
      'failed',
      seed: '1',
      runs: 4,
      reason: 'check',
      message: 'm',
      steps: [],
    );

Reported ok(String file, String name) => Reported(file, name, 'passed');

Decision run({
  List<LawRecord> records = const [],
  List<Reported>? tests,
  List<String> files = const [fa],
  RunnerResult? result,
  String? law,
  List<ReadRecord> extra = const [],
}) =>
    decide(
      cwd: cwd,
      lawFiles: files,
      run: result ??
          RunnerResult(
            tests ??
                [
                  for (final r in records)
                    if (r.state != 'filtered') ok(fa, r.law)
                ],
          ),
      records: [
        for (final r in records) ReadRecord.ok('${r.law}.json', r),
        ...extra
      ],
      law: law,
    );

Matcher cause(String part) => predicate<Decision>(
      (d) => d.causes.any((c) => c.text.contains(part)),
      'has a cause with "$part"',
    );

void main() {
  test('all passed gives 0 and the laws in name order', () {
    final d = run(records: [passed('b'), passed('a')]);
    expect(d.code, 0);
    expect(d.causes, isEmpty);
    expect(d.laws.map((r) => r.law), ['a', 'b']);
  });

  test('a failed law gives 1', () {
    final d = run(records: [passed('a'), failed('b')]);
    expect(d.code, 1);
    expect(d.causes, isEmpty);
  });

  test('names sort by code unit', () {
    final d = run(records: [passed('b'), passed('B'), passed('_a')]);
    expect(d.laws.map((r) => r.law), ['B', '_a', 'b']);
  });

  test('no record gives 2', () {
    expect(run(), cause('no record of a law exists'));
    expect(run().code, 2);
  });

  test('a law that did not run gives 2 and the failure stays in the laws', () {
    final dnr = LawRecord('b', 'did not run', cause: 'hook failure x');
    final d = run(records: [failed('a'), dnr]);
    expect(d.code, 2);
    expect(d, cause('law b did not run: hook failure x'));
    expect(d.laws.map((r) => r.law), ['a', 'b']);
  });

  test('a started record means the process ended', () {
    final d = run(
      records: [LawRecord('a', 'started', seed: '9')],
      tests: [],
    );
    expect(d.code, 2);
    expect(d, cause('law a did not finish, seed 9'));
  });

  test('a registered record means the test never started', () {
    final d = run(records: [LawRecord('a', 'registered')], tests: []);
    expect(d.code, 2);
    expect(d, cause('law a was registered, but its test did not start'));
  });

  test('a record that cannot be read gives 2', () {
    final d = run(
      records: [passed('a')],
      extra: [ReadRecord.bad('x.json', 'the record has no object')],
    );
    expect(d.code, 2);
    expect(d, cause('x.json cannot be read: the record has no object'));
  });

  test('two laws with one name give 2 and the name is not listed', () {
    final d = run(
      records: [passed('a'), passed('a'), passed('b')],
      tests: [ok(fa, 'a'), ok(fb, 'a'), ok(fa, 'b')],
      files: [fa, fb],
    );
    expect(d.code, 2);
    expect(d, cause('law a has 2 lawTest calls'));
    expect(d.laws.map((r) => r.law), ['b']);
  });

  test('two laws with one name keep the failed record, never the passed one',
      () {
    final d = run(
      records: [passed('a'), failed('a'), passed('b')],
      tests: [ok(fa, 'a'), ok(fb, 'a'), ok(fa, 'b')],
      files: [fa, fb],
    );
    expect(d.code, 2);
    expect(d, cause('law a has 2 lawTest calls'));
    expect(d.laws.map((r) => [r.law, r.state]), [
      ['a', 'failed'],
      ['b', 'passed'],
    ]);
    expect(d.laws.first.seed, '1');
  });

  test('with --law only a duplicate of the selected name counts', () {
    final one = [
      passed('a'),
      LawRecord('b', 'filtered'),
      LawRecord('b', 'filtered')
    ];
    final d = run(records: one, tests: [ok(fa, 'a')], law: 'a');
    expect(d.code, 0);
    expect(d.laws.map((r) => r.law), ['a']);
  });

  test('--law selects one law and filtered laws are not listed', () {
    final d = run(
      records: [passed('a'), LawRecord('b', 'filtered')],
      tests: [ok(fa, 'a')],
      law: 'a',
    );
    expect(d.code, 0);
    expect(d.laws.map((r) => r.law), ['a']);
  });

  test('an unknown --law gives 2 and lists the known laws', () {
    final d = run(
      records: [LawRecord('a', 'filtered'), LawRecord('b', 'filtered')],
      tests: [],
      law: 'zzz',
    );
    expect(d.code, 2);
    expect(d, cause('--law=zzz matches no law. Known laws: a, b'));
  });

  test('a skipped test gives 2', () {
    final d = run(
      records: [passed('a')],
      tests: [ok(fa, 'a'), Reported(fa, 'a', 'skipped')],
    );
    expect(d.code, 2);
    expect(d, cause('was skipped'));
  });

  test('a reported test with no record is not a law', () {
    final d =
        run(records: [passed('a')], tests: [ok(fa, 'a'), ok(fa, 'other')]);
    expect(d.code, 2);
    expect(d, cause('test other in laws/a_test.dart passed and has no record'));
  });

  test(
      'a failed test that no failed record explains gives 2 with the runner error',
      () {
    final d = run(
      records: [passed('a')],
      tests: [Reported(fa, 'a', 'failed', error: 'boom')],
    );
    expect(d.code, 2);
    expect(d, cause('failed, and no failed law record explains it'));
    expect(d.causes.single.raw, 'boom');
  });

  test('a failed test with a failed record is the failure of the law', () {
    final d = run(
      records: [failed('a')],
      tests: [Reported(fa, 'a', 'failed', error: 'FAILED a')],
    );
    expect(d.code, 1);
  });

  test('a test that the runner did not report gives 2', () {
    final d = run(records: [passed('a'), passed('b')], tests: [ok(fa, 'a')]);
    expect(d.code, 2);
    expect(d, cause('law b names test b, which the runner did not report'));
  });

  test('a retried test gives 2', () {
    final d = run(
      records: [passed('a')],
      tests: [Reported(fa, 'a', 'passed', retried: true)],
    );
    expect(d.code, 2);
    expect(d, cause('was retried'));
  });

  test('a file that failed to load, and an error outside a test, give 2', () {
    final d = run(
      records: [passed('a')],
      result: RunnerResult(
        [ok(fa, 'a')],
        failedFiles: [FailedFile(fb, 'syntax error')],
        errors: ['setUpAll failed'],
      ),
      files: [fa, fb],
    );
    expect(d.code, 2);
    expect(d, cause('law file laws/b_test.dart failed to load'));
    expect(d.causes.map((c) => c.raw),
        containsAll(['syntax error', 'setUpAll failed']));
  });

  test('a law file that reported no test gives 2, unless --law is set', () {
    final records = [passed('a')];
    final tests = [ok(fa, 'a')];
    final d = run(records: records, tests: tests, files: [fa, fb]);
    expect(d.code, 2);
    expect(
        d,
        cause(
            'law file laws/b_test.dart has no test that the runner reported'));
    expect(
        run(records: records, tests: tests, files: [fa, fb], law: 'a').code, 0);
  });

  test(
      'a run that the command stopped gives 2 with the reason, and keeps a failure',
      () {
    final records = [failed('a'), LawRecord('b', 'started', seed: '9')];
    final d = run(
      records: records,
      tests: [Reported(fa, 'a', 'failed')],
      result: const RunnerResult(
        [Reported(fa, 'a', 'failed')],
        done: false,
        exitCode: -15,
        stopped: 'the time limit of 3 seconds ended the run',
      ),
    );
    expect(d.code, 2);
    expect(d, cause('the time limit of 3 seconds ended the run'));
    expect(d, cause('law b did not finish, seed 9'));
    expect(d.causes.any((c) => c.text.contains('did not report the end')),
        isFalse);
    expect(d.laws.map((r) => [r.law, r.state]), [
      ['a', 'failed'],
      ['b', 'started'],
    ]);
  });

  test(
      'no done event, and a runner that exits with a code while all passed, give 2',
      () {
    final tests = [ok(fa, 'a')];
    final records = [passed('a')];
    final d = run(
        records: records,
        result: RunnerResult(tests, done: false, stderr: 'dying'));
    expect(d.code, 2);
    expect(d, cause('did not report the end of the run'));
    final e = run(records: records, result: RunnerResult(tests, exitCode: 65));
    expect(e.code, 2);
    expect(e, cause('exited with code 65'));
    // A failed law makes the runner exit with 1: that is not a cause.
    final f = run(
      records: [failed('a')],
      result: RunnerResult([Reported(fa, 'a', 'failed')], exitCode: 1),
    );
    expect(f.code, 1);
  });

  test('text from a law is escaped in a cause', () {
    final d =
        run(records: [LawRecord('a\nb', 'did not run', cause: 'x')], tests: []);
    expect(d.causes.map((c) => c.text).join(), isNot(contains('\n')));
  });
}
