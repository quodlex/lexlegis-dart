import 'package:lexlegis/src/report.dart';
import 'package:lexlegis/src/types.dart';
import 'package:test/test.dart';

Report failed(
        {List<ReportStep>? steps,
        int runs = 17,
        String msg = 'balance is -1'}) =>
    Report(
      'wallet',
      7,
      runs,
      reason: Reason.check,
      message: msg,
      steps: steps ??
          [
            ReportStep('open', {}),
            ReportStep('withdraw', {'amount': '101', 'note': '"a"'}),
            ReportStep('close', {})..rejected = true,
          ],
    );

void main() {
  test('the failure block lists message, numbered steps and the replay line',
      () {
    expect(failureBlock(failed()), '''
FAILED wallet (check), seed 7, 17 runs
  balance is -1
  1. open()
  2. withdraw(amount: 101, note: "a")
  3. close() (rejected)
  replay: LEXLEGIS_SEED=7 dart run lexlegis --law=wallet''');
  });

  test('one run is singular and no step says so', () {
    final text = failureBlock(failed(steps: [], runs: 1));
    expect(text, startsWith('FAILED wallet (check), seed 7, 1 run\n'));
    expect(text, contains('\n  no step ran\n'));
  });

  test('a message cannot pass as a report line or act on a terminal', () {
    final text = failureBlock(failed(msg: 'x\u001b[31m\nsecond'));
    expect(text, contains('  x\\x1b[31m\n  second\n'));
    expect(text, isNot(contains('\u001b')));
  });

  test('the hook failure text keeps the failure found before the stop', () {
    expect(hookFailureText('hook failed', 5, null), 'hook failed\nseed 5');
    final text = hookFailureText('hook failed', 7, failed(steps: []));
    expect(
        text,
        startsWith(
            'hook failed\nfailure before the stop (check), seed 7, 17 runs\n'));
    expect(text, contains('\n  balance is -1\n'));
  });
}
