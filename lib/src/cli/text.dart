import '../escape.dart';
import '../record.dart';
import '../report.dart';
import '../types.dart';

// The text report. It goes to standard output, with no colour.

Report _asReport(LawRecord r) => Report(
      r.law,
      int.parse(r.seed ?? '0'),
      r.runs ?? 0,
      reason: r.reason == null ? null : Reason.values.byName(r.reason!),
      message: r.message,
      steps: [
        for (final s in r.steps ?? const <RecordStep>[])
          ReportStep(s.action, s.input)..rejected = s.rejected,
      ],
    );

/// Why a law did not run. A law that started and has no result was stopped.
String _causeOf(LawRecord r) => switch (r.state) {
      'registered' => 'the runner did not start the test of the law',
      'started' =>
        'the test process ended or the runner stopped the test before the law finished',
      _ => r.cause ?? '',
    };

String _block(LawRecord r) {
  if (r.state == 'passed') {
    return 'PASSED ${escape(r.law)}, seed ${r.seed}, ${runs(r.runs ?? 0)}';
  }
  if (r.state == 'failed') return failureBlock(_asReport(r));
  final seed = r.seed == null ? '' : ', seed ${r.seed}';
  return [
    'DID NOT RUN ${escape(r.law)}$seed',
    for (final l in escape(_causeOf(r), lines: true).split('\n')) '  $l',
    // A failure that the law found before it stopped.
    if (r.reason != null) ...[
      '  failure before the stop (${r.reason}), ${runs(r.runs ?? 0)}',
      for (final l in failureBody(_asReport(r))) '    $l',
    ],
  ].join('\n');
}

/// The text report of the laws in the order given, and the summary line with the exit code.
String textReport(List<LawRecord> laws, int code) {
  int count(String state) => laws.where((r) => r.state == state).length;
  final n = laws.length;
  final head =
      '$n ${n == 1 ? 'law' : 'laws'}: ${count('passed')} passed, ${count('failed')} failed';
  final summary = switch (code) {
    0 => '$head. No failure was found. Exit 0.',
    2 =>
      '$head, ${n - count('passed') - count('failed')} did not run. Incomplete: other laws can be missing. Exit 2.',
    _ => '$head. Exit $code.',
  };
  return '${[...laws.map(_block), summary].join('\n\n')}\n';
}
