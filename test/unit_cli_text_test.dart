import 'package:lexlegis/src/cli/text.dart';
import 'package:lexlegis/src/record.dart';
import 'package:test/test.dart';

LawRecord passed(String n, {int runs = 500}) =>
    LawRecord(n, 'passed', seed: '12', runs: runs);
LawRecord failed(String n) => LawRecord(
      n,
      'failed',
      seed: '48213',
      runs: 17,
      reason: 'check',
      message: 'balance is -1',
      steps: [
        RecordStep('withdraw', {'amount': '101'}, false),
      ],
    );

void main() {
  test('exit 0 says that no failure was found', () {
    expect(textReport([passed('a'), passed('b', runs: 1)], 0), '''
PASSED a, seed 12, 500 runs

PASSED b, seed 12, 1 run

2 laws: 2 passed, 0 failed. No failure was found. Exit 0.
''');
  });

  test('exit 1 shows the failure with its seed and the replay line', () {
    expect(textReport([passed('a'), failed('w')], 1), '''
PASSED a, seed 12, 500 runs

FAILED w (check), seed 48213, 17 runs
  balance is -1
  1. withdraw(amount: 101)
  replay: LEXLEGIS_SEED=48213 dart run lexlegis --law=w

2 laws: 1 passed, 1 failed. Exit 1.
''');
  });

  test('exit 2 keeps the failure and shows the laws that did not run', () {
    final dnr =
        LawRecord('b', 'did not run', cause: 'law b: no action\nsecond line');
    final started = LawRecord('c', 'started', seed: '5');
    final registered = LawRecord('d', 'registered');
    final kept = LawRecord(
      'e',
      'did not run',
      cause: 'hook failure',
      seed: '3',
      runs: 2,
      reason: 'error',
      message: 'boom',
      steps: [],
    );
    expect(textReport([failed('a'), dnr, started, registered, kept], 2), '''
FAILED a (check), seed 48213, 17 runs
  balance is -1
  1. withdraw(amount: 101)
  replay: LEXLEGIS_SEED=48213 dart run lexlegis --law=a

DID NOT RUN b
  law b: no action
  second line

DID NOT RUN c, seed 5
  the test process ended or the runner stopped the test before the law finished

DID NOT RUN d
  the runner did not start the test of the law

DID NOT RUN e, seed 3
  hook failure
  failure before the stop (error), 2 runs
    boom
    no step ran
    replay: LEXLEGIS_SEED=3 dart run lexlegis --law=e

5 laws: 0 passed, 1 failed, 4 did not run. Incomplete: other laws can be missing. Exit 2.
''');
  });

  test('no law at exit 2 still prints a summary', () {
    expect(textReport([], 2),
        '0 laws: 0 passed, 0 failed, 0 did not run. Incomplete: other laws can be missing. Exit 2.\n');
  });
}
