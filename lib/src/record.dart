import 'dart:convert';

/// The state of a law record. `registered` is written when `lawTest` is called, `filtered` for a law that `--law`
/// did not select, `started` when the test starts.
const recordStates = {
  'registered',
  'started',
  'passed',
  'failed',
  'filtered',
  'did not run',
};

class RecordStep {
  RecordStep(this.action, this.input, this.rejected);

  final String action;

  /// Each input name with the JSON text of its value, encoded before the call, in declared order.
  final Map<String, String> input;
  final bool rejected;

  Map<String, Object?> toJson() => {
        'action': action,
        'input': input,
        'rejected': rejected,
      };
}

/// What `lawTest` tells the command about one law.
class LawRecord {
  LawRecord(
    this.law,
    this.state, {
    this.seed,
    this.reason,
    this.message,
    this.runs,
    this.steps,
    this.cause,
  });

  final String law;
  String state;

  /// Decimal digits.
  String? seed;
  String? reason;
  String? message;
  int? runs;
  List<RecordStep>? steps;

  /// Why the law did not run. A `did not run` record also keeps a failure that the law found before a hook failure.
  String? cause;

  Map<String, Object?> toJson() => {
        'law': law,
        'state': state,
        if (seed != null) 'seed': seed,
        if (reason != null) 'reason': reason,
        if (message != null) 'message': message,
        if (runs != null) 'runs': runs,
        if (steps != null) 'steps': [for (final s in steps!) s.toJson()],
        if (cause != null) 'cause': cause,
      };
}

Never _fail(String what) => throw FormatException('the record has $what');

bool _isJson(Object? v) {
  if (v is! String) return false;
  try {
    jsonDecode(v);
    return true;
  } on FormatException {
    return false;
  }
}

List<RecordStep> _steps(Object? v) {
  if (v is! List<Object?>) _fail('steps of the wrong form');
  return [
    for (final s in v)
      if (s is Map<String, Object?> &&
          s['action'] is String &&
          s['rejected'] is bool &&
          s['input'] is Map<String, Object?> &&
          (s['input'] as Map<String, Object?>).values.every(_isJson))
        RecordStep(
          s['action'] as String,
          {
            for (final e in (s['input'] as Map<String, Object?>).entries)
              e.key: e.value as String,
          },
          s['rejected'] as bool,
        )
      else
        _fail('steps of the wrong form'),
  ];
}

/// Parses and checks a record file. The command writes seeds and inputs into the JSON report as they are, so a record
/// must hold digits for the seed and JSON text for each input. Throws a `FormatException` if the record is not valid.
LawRecord parseRecord(String text) {
  final r = jsonDecode(text);
  if (r is! Map<String, Object?>) _fail('no object');
  final law = r['law'];
  final state = r['state'];
  if (law is! String) _fail('no law name');
  if (state is! String || !recordStates.contains(state)) {
    _fail('an unknown state');
  }
  final seed = r['seed'];
  if (seed != null &&
      (seed is! String || !RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(seed))) {
    _fail('a seed that is not decimal digits');
  }
  final runs = r['runs'];
  if (runs != null && (runs is! int || runs < 0)) {
    _fail('runs that are not a whole number');
  }
  if (r['message'] != null && r['message'] is! String) {
    _fail('a message that is not text');
  }
  if (r['cause'] != null && r['cause'] is! String) {
    _fail('a cause that is not text');
  }
  final reason = r['reason'];
  if (reason != null && !const ['check', 'error', 'vacuous'].contains(reason)) {
    _fail('an unknown reason');
  }
  final steps = r['steps'] == null ? null : _steps(r['steps']);
  bool missing(List<Object?> fields) => fields.contains(null);
  if (state == 'passed' && missing([seed, runs])) {
    _fail('no seed or runs for a passed law');
  }
  if (state == 'failed' && missing([seed, runs, reason, r['message'], steps])) {
    _fail('a failed law with a missing field');
  }
  if (state == 'did not run' && r['cause'] == null) {
    _fail('no cause for a law that did not run');
  }
  if (reason != null && missing([seed, runs, r['message'], steps])) {
    _fail('a kept failure with a missing field');
  }
  return LawRecord(
    law,
    state,
    seed: seed as String?,
    reason: reason as String?,
    message: r['message'] as String?,
    runs: runs as int?,
    steps: steps,
    cause: r['cause'] as String?,
  );
}
