import 'draw.dart';
import 'errors.dart';
import 'law.dart';
import 'name.dart';
import 'prng.dart';
import 'run.dart';
import 'shrink.dart';
import 'types.dart';
import 'validate.dart';

/// Runs the search of one law with this seed. `first` is the object of the registration call, if there was one.
///
/// The factory call here is the test start call: it is not a run. A configuration error or a hook failure is thrown.
/// The first failing run ends the search.
Future<Report> runLaw(
  Object? Function() factory, {
  required int seed,
  Law? first,
}) async {
  final seen = Set<Law>.identity();
  if (first != null) seen.add(first);
  final probe = callFactory(factory, first, seen);
  final name = lawNameOf(probe);
  try {
    final runs = readLimit('runs', probe.runs);
    final maxActions = readLimit('maxActions', probe.maxActions);
    readRejections(probe);
    final cls = first ?? probe;
    final rng = Rng(seed);
    final ctx = Ctx(
      name: name,
      factory: () => callFactory(factory, cls, seen),
      maxActions: maxActions,
    );
    Report failed(Failure f, List<ReportStep> steps) => Report(
          name,
          seed,
          ctx.count,
          reason: f.reason,
          message: f.message,
          steps: steps,
        );

    for (var r = 0; r < runs; r++) {
      final Outcome o;
      try {
        o = await runOnce(ctx, randomChooser(rng));
      } on HookError catch (e) {
        // A run that failed and then had a hook failure keeps its failure.
        final f = e.run?.failure;
        if (f != null) e.found = failed(f, e.run!.steps);
        rethrow;
      }
      final f = o.failure;
      if (f != null) return await _settle(ctx, o, failed);
    }
    final vacuous = vacuity(ctx.tally);
    if (vacuous != null) return failed(Failure(Reason.vacuous, vacuous), []);
    return Report(name, seed, ctx.count);
  } on ConfigurationError catch (e) {
    throw e.where.any((w) => w.startsWith('law ')) ? e : e.within('law $name');
  }
}

/// The end of the message of a failure that did not repeat.
const noRepeat = 'the failure did not repeat, so these are the original steps';

typedef _Fail = Report Function(Failure f, List<ReportStep> steps);

/// A hook failure or a configuration error in the repeat or in shrinking keeps the best failure so far.
Object _stopped(Object e, Report found) {
  if (e is HookError) e.found = found;
  if (e is ConfigurationError) e.found = found;
  return e;
}

/// The report of a search run that failed: repeat it once, then shrink it.
Future<Report> _settle(Ctx ctx, Outcome o, _Fail failed) async {
  // The repeat and each candidate use the one run function.
  Future<Outcome> replay(List<Recorded> steps) =>
      runOnce(ctx, replayChooser(steps));
  final Outcome repeat;
  try {
    repeat = await replay(o.taken);
  } catch (e, st) {
    Error.throwWithStackTrace(_stopped(e, failed(o.failure!, o.steps)), st);
  }
  final f = o.failure!;
  if (!sameFailure(repeat.failure, f)) {
    return failed(
      Failure(f.reason, '${f.message}; $noRepeat', f.errType),
      o.steps,
    );
  }
  final s = await shrink(replay, o.taken, repeat);
  final report = failed(s.best.failure!, s.best.steps);
  if (s.stop != null) throw _stopped(s.stop!, report);
  return report;
}

/// The vacuous message after a search with no failure, or null if the law is not vacuous.
String? vacuity(Tally t) {
  final lines = <String>[];
  for (final a in t.actions) {
    if (a.accepted > 0) continue;
    if (a.available == 0) {
      lines.add(
        'action ${a.name}: never available. Check its condition and its choice functions.',
      );
    } else if (a.selected == 0) {
      lines.add(
        'action ${a.name}: never selected. Raise runs() or maxActions().',
      );
    } else {
      lines.add(
        'action ${a.name}: always rejected (${a.rejection}). Check its inputs, its condition and rejections().',
      );
    }
  }
  if (t.verified == 0) {
    lines.add(
      'no check verified anything in any run. Call c.verify in check. A passing expect is not a verification.',
    );
  }
  if (lines.isEmpty) return null;
  return [
    'no failure was found, but the search tested too little:',
    ...lines,
  ].join('\n');
}
