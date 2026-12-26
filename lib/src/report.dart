import 'escape.dart';
import 'types.dart';

/// The failure text of a law. `lawTest` gives it to the runner, and the command prints the same block.
String runs(int n) => '$n ${n == 1 ? 'run' : 'runs'}';

/// The lines of a text: each line of a message gets the indent, so it cannot pass as a report line.
List<String> _lines(String text) => escape(text, lines: true).split('\n');

/// The replay line of a law.
String replayLine(String name, int seed) =>
    'replay: LEXLEGIS_SEED=$seed dart run lexlegis --law=${escape(name)}';

/// Message, numbered steps and the replay line of a failed law, without indent.
List<String> failureBody(Report r) {
  final steps = r.steps ?? const <ReportStep>[];
  return [
    ..._lines(r.message ?? ''),
    if (steps.isEmpty)
      'no step ran'
    else
      for (var i = 0; i < steps.length; i++)
        '${i + 1}. ${escape(steps[i].action)}(${[
          for (final e in steps[i].input.entries)
            '${escape(e.key)}: ${escape(e.value)}',
        ].join(', ')})${steps[i].rejected ? ' (rejected)' : ''}',
    replayLine(r.name, r.seed),
  ];
}

/// The failure block of a failed law.
String failureBlock(Report r) => [
      'FAILED ${escape(r.name)} (${r.reason?.name}), seed ${r.seed}, ${runs(r.runs)}',
      for (final l in failureBody(r)) '  $l',
    ].join('\n');

/// The text after a hook failure: the hook failure first, then the failure that the law found before it with its seed,
/// or else the seed.
String hookFailureText(String cause, int seed, Report? found) {
  if (found == null) return [..._lines(cause), 'seed $seed'].join('\n');
  return [
    ..._lines(cause),
    'failure before the stop (${found.reason?.name}), seed $seed, ${runs(found.runs)}',
    for (final l in failureBody(found)) '  $l',
  ].join('\n');
}
