import 'dart:async';

import 'encode.dart';
import 'errors.dart';
import 'gen.dart';
import 'law.dart';
import 'thrown.dart';
import 'types.dart';
import 'validate.dart';

/// One run: factory, beforeRun, the body, afterRun. Search, repeat and shrinking all use it.
///
/// A hook failure throws a `HookError`. afterRun runs even if beforeRun or the body failed.
Future<Outcome> runOnce(Ctx ctx, Choose choose) async {
  final law = ctx.factory();
  ctx.count++;
  final failures = <String>[];
  Object? cause;
  Future<void> hook(String name, FutureOr<void> Function() call) async {
    try {
      await call();
    } catch (e) {
      if (failures.isEmpty) cause = e;
      failures.add(
        'lexlegis: hook failure: law ${ctx.name}, $name, run ${ctx.count}: ${describeThrown(e, noText)}',
      );
    }
  }

  Outcome? out;
  Object? bodyError;
  await hook('beforeRun', law.beforeRun);
  if (failures.isEmpty) {
    try {
      out = await _body(ctx, law, choose);
    } catch (e) {
      bodyError = e;
    }
  }
  await hook('afterRun', law.afterRun);
  if (failures.isNotEmpty) {
    // A configuration error of the same run follows on its own line.
    final b = bodyError;
    if (b != null) {
      failures.add(
        b is ConfigurationError
            ? b.within('law ${ctx.name}').message
            : describeThrown(b),
      );
    }
    throw HookError(failures.join('\n'), cause, out);
  }
  return out ?? (throw bodyError!);
}

Future<Outcome> _body(Ctx ctx, Law law, Choose choose) async {
  final out = Outcome();
  var source = 'setup';
  void at(String s) => source = s;
  void fail(Reason reason, String message, [Object? e]) => out.failure =
      Failure(reason, message, reason == Reason.error ? typeName(e) : null);
  Future<bool> check() async {
    source = 'check';
    final failed = await _runCheck(ctx, law);
    if (failed == null) return true;
    fail(Reason.check, failed);
    return false;
  }

  try {
    await law.given();
    source = 'actions';
    final actions = checkActions(law.actions());
    final rejections = _prepare(ctx, law, actions);

    if (!await check()) return out;
    for (var n = ctx.maxActions; n > 0; n--) {
      if (!await _act(ctx, actions, rejections, choose, out, at)) break;
      if (!await check()) return out;
    }
  } on ConfigurationError catch (e) {
    throw e.where.isNotEmpty ? e : e.within(source);
  } catch (e) {
    fail(Reason.error, '$source: ${describeThrown(e)}', e);
  }
  return out;
}

/// Checks that the actions match those of earlier runs, reads the rejections, and sets up the tally on the first run.
List<Rejection> _prepare(Ctx ctx, Law law, List<Action> actions) {
  final decl = declarations(actions);
  final earlier = ctx.earlier;
  if (earlier == null) {
    ctx.earlier = decl;
  } else {
    checkSame(earlier, decl);
  }
  final rejections = readRejections(law);
  if (ctx.tally.actions.isEmpty) {
    ctx.tally.actions = [for (final a in actions) ActionTally(a.name)];
  }
  return rejections;
}

/// Runs `check` once. Returns the failure message, or null if the check passed. Other errors are thrown.
Future<String?> _runCheck(Ctx ctx, Law law) async {
  final c = C();
  try {
    await law.check(c);
  } catch (e) {
    c.closed = true;
    if (!isFailedVerification(e)) rethrow;
    return assertionMessage(e);
  }
  c.closed = true;
  if (c.count > 0) ctx.tally.verified++;
  return c.failed;
}

/// Chooses and calls one action. Returns false if no action was chosen. `at` gets the source before each call of law code.
Future<bool> _act(
  Ctx ctx,
  List<Action> actions,
  List<Rejection> rejections,
  Choose choose,
  Outcome out,
  void Function(String) at,
) async {
  final tally = ctx.tally.actions;
  final avail = _available(actions, at);
  for (final c in avail) {
    tally[c.index].available++;
  }
  if (avail.isEmpty) return false;
  final p = choose(avail, actions);
  if (p == null) return false;

  final c = avail[p.pick];
  final a = actions[c.index];
  tally[c.index].selected++;
  final values = <String, Object?>{};
  for (var i = 0; i < a.inputs.length; i++) {
    final list = c.lists[i]; // set only for a choice input
    values[a.inputs[i].key] =
        list == null ? p.args[i].v : list[p.args[i].v! as int];
  }
  // Encoded before the call, so a call that changes its argument does not change the report.
  final step = ReportStep(a.name, {
    for (final e in values.entries) e.key: encode(e.value),
  });
  out.steps.add(step);
  out.taken.add(Recorded(c.index, p.args));
  at('action "${a.name}"');
  try {
    await a.call(values);
    tally[c.index].accepted++;
  } catch (e) {
    if (e is ConfigurationError || !rejections.any((r) => r(e))) rethrow;
    step.rejected = true;
    tally[c.index].rejection ??= describeThrown(e);
  }
  return true;
}

/// The available actions: first each condition in declared order, then the computed lists of each action
/// whose condition is true, in input order. `at` gets the source before each call of law code.
List<Candidate> _available(List<Action> actions, void Function(String) at) {
  final open = <bool>[];
  for (final a in actions) {
    final cond = a.cond;
    if (cond == null) {
      open.add(true);
      continue;
    }
    at('condition "${a.name}"');
    final v = cond() as Object?;
    open.add(checkCondition(a.name, v));
  }
  final avail = <Candidate>[];
  for (var index = 0; index < actions.length; index++) {
    if (!open[index]) continue;
    final a = actions[index];
    at('choice "${a.name}"');
    final lists = <List<Object?>?>[];
    for (final MapEntry(key: key, value: g) in a.inputs) {
      final s = g.spec;
      lists.add(
        s is! ChoiceSpec
            ? null
            : s.fn != null
                ? checkList(a.name, key, s.fn!())
                : s.list,
      );
    }
    if (lists.any((l) => l != null && l.isEmpty)) continue;
    avail.add(Candidate(index, lists));
  }
  return avail;
}
