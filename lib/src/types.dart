import 'gen.dart';
import 'law.dart';
import 'validate.dart';

/// One drawn input. A choice stores the position in the list.
class Arg {
  const Arg(this.spec, this.v);
  final Spec spec;
  final Object? v;
}

/// One step as the engine took it, to replay it.
class Recorded {
  const Recorded(this.a, this.args);
  final int a;
  final List<Arg> args;
}

/// An action that is available now. `lists` holds the list of each choice input and null for the others.
class Candidate {
  const Candidate(this.index, this.lists);
  final int index;
  final List<List<Object?>?> lists;
}

class NextStep {
  const NextStep(this.pick, this.args);
  final int pick;
  final List<Arg> args;
}

/// Picks the next step from the available actions, or null to end the run.
typedef Choose = NextStep? Function(
  List<Candidate> avail,
  List<Action> actions,
);

enum Reason { check, error, vacuous }

class Failure {
  const Failure(this.reason, this.message, [this.errType]);
  final Reason reason;
  final String message;

  /// For `error`: the type of the thrown value. Two failures with different types are not the same failure.
  final String? errType;
}

class ReportStep {
  ReportStep(this.action, this.input);
  final String action;

  /// Each input name with the JSON text of its value, in declared order.
  final Map<String, String> input;
  bool rejected = false;
}

/// The result of one run.
class Outcome {
  Failure? failure;
  final steps = <ReportStep>[];
  final taken = <Recorded>[];
}

/// The result of one law. A passed law has no reason, message or steps.
class Report {
  const Report(
    this.name,
    this.seed,
    this.runs, {
    this.reason,
    this.message,
    this.steps,
  });
  final String name;
  final int seed;
  final int runs;
  final Reason? reason;
  final String? message;
  final List<ReportStep>? steps;

  bool get passed => reason == null;
}

/// What the search saw of one action, for vacuity.
class ActionTally {
  ActionTally(this.name);
  final String name;
  int available = 0;
  int selected = 0;
  int accepted = 0;

  /// One rejection to quote.
  String? rejection;
}

class Tally {
  List<ActionTally> actions = [];

  /// The number of checks that verified something.
  int verified = 0;
}

class Ctx {
  Ctx({required this.name, required this.factory, required this.maxActions});

  /// The law name, for hook failure messages.
  final String name;

  /// Returns a checked new law object for a run.
  final Law Function() factory;

  /// Read once at test start.
  final int maxActions;
  int count = 0;
  final tally = Tally();
  Declarations? earlier;
}
