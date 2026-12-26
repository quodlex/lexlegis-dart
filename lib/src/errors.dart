import 'types.dart' show Outcome, Report;

/// A wrong declaration in a law or a wrong call of the library. It is never a rejection.
///
/// `where` names the place, outer first, for example `law wallet` and `action withdraw`.
class ConfigurationError extends Error {
  ConfigurationError(this.what, [this.where = const []])
      : message = 'lexlegis: configuration error: '
            '${where.isEmpty ? '' : '${where.join(', ')}: '}$what';

  final String message;
  final String what;
  final List<String> where;

  /// The failure that the law found before this error stopped the repeat or shrinking. Internal.
  Report? found;

  /// The same error with `place` before the places it already names.
  ConfigurationError within(String place) =>
      ConfigurationError(what, [place, ...where])..found = found;

  @override
  String toString() => message;
}

/// A reset hook failed. The search stops and the law did not run (exit code 2).
///
/// The message has one line for each failed hook. `cause` is the first value that a hook threw.
class HookError extends Error {
  HookError(this.message, this.cause, [this.run]);

  final String message;
  final Object? cause;

  /// The outcome of the body of the run, if the body ran to its end. Internal.
  final Outcome? run;

  /// The failure that the law found before the hook failed. Internal.
  Report? found;

  @override
  String toString() => message;
}
