import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'engine.dart';
import 'errors.dart';
import 'escape.dart';
import 'law.dart';
import 'name.dart';
import 'record.dart';
import 'report.dart';
import 'seed.dart';
import 'thrown.dart';
import 'types.dart';
import 'validate.dart';

/// The glue that `lawTest` calls. Only this file and `lib/test.dart` read the environment.

/// The error that `lawTest` throws from a test, or at load. The message is escaped.
class LawTestError implements Exception {
  LawTestError(String text) : message = escape(text, lines: true);
  final String message;

  @override
  String toString() => message;
}

/// The law of a `lawTest` call, and the record file of the law if the command asked for records.
class Registered {
  Registered._(
      this.name, this.first, this.dir, this.only, this.path, this.record);

  final String name;

  /// The object of the registration call: the engine reads the declarations from it.
  final Law first;

  /// The report directory of the command, if it runs the laws.
  final String? dir;

  /// The law that `--law` selected, if any.
  final String? only;
  final String? path;
  final LawRecord? record;

  /// False for a law that `--law` did not select: it registers no test.
  bool get selected => only == null || only == name;
}

String? _set(String? v) => v == null || v.isEmpty ? null : v;

/// The registration call: checks the factory, calls it once, derives the law name, and writes the first record.
Registered register(Law Function() factory, Map<String, String> env) {
  final Law first;
  try {
    first = callFactory(factory, null, Set<Law>.identity());
  } on ConfigurationError catch (e) {
    // The error reaches the runner output when the file loads, outside a test.
    throw LawTestError(e.message);
  }
  final String name;
  try {
    name = lawNameOf(first);
  } on ConfigurationError catch (e) {
    throw LawTestError(e.message);
  }
  final dir = _set(env['LEXLEGIS_REPORT_DIR']);
  if (dir == null) return Registered._(name, first, null, null, null, null);
  final only = _set(env['LEXLEGIS_LAW']);
  final path = '$dir/${_id()}.json';
  final record = LawRecord(
    name,
    only != null && only != name ? 'filtered' : 'registered',
  );
  _write(path, record, exclusive: true);
  return Registered._(name, first, dir, only, path, record);
}

String _id() {
  final r = Random.secure();
  return List.generate(
      4, (_) => r.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')).join();
}

/// The body of the test of one law. With a report directory it writes the `started` record first and the final record
/// last. It throws if the law did not pass.
Future<void> runTest(
  Law Function() factory,
  Registered reg,
  Map<String, String> env, {
  int Function()? fresh,
}) async {
  final record = reg.record;
  void save() {
    if (record != null) _write(reg.path!, record);
  }

  record?.state = 'started';
  save();
  final dir = reg.dir;
  final stopped = dir == null ? null : _readStop(dir, reg.name);
  String? error;
  if (stopped != null) {
    error =
        'lexlegis: law ${reg.name} did not run: law ${stopped.isEmpty ? 'another law' : stopped} had a hook failure';
    record
      ?..state = 'did not run'
      ..cause = error;
  } else {
    error = await _runRecorded(factory, reg, env, fresh, record, save);
  }
  try {
    save();
  } on LawTestError catch (e) {
    // A record error: the record stays started, and the runner output keeps the result of the law.
    throw LawTestError('${e.message}${error == null ? '' : '\n$error'}');
  }
  if (error != null) throw LawTestError(error);
}

/// Runs the law and fills the record. Returns the text of the error that the test throws, or null if the law passed.
Future<String?> _runRecorded(
  Law Function() factory,
  Registered reg,
  Map<String, String> env,
  int Function()? fresh,
  LawRecord? record,
  void Function() save,
) async {
  int? seed;
  try {
    seed = readSeed(env, fresh);
    record?.seed = '$seed';
    save();
    final r = await runLaw(factory, seed: seed, first: reg.first);
    record
      ?..state = r.passed ? 'passed' : 'failed'
      ..runs = r.runs;
    if (r.passed) return null;
    if (record != null) _failureFields(record, r);
    return failureBlock(r);
  } on ConfigurationError catch (e) {
    return _didNotRun(e, e.found, reg, record, seed);
  } on HookError catch (e) {
    // A hook failure before the seed is read cannot happen: the hooks run inside runLaw.
    return _didNotRun(e, e.found, reg, record, seed);
  }
}

void _failureFields(LawRecord record, Report r) {
  record
    ..reason = r.reason?.name
    ..message = r.message
    ..steps = [
      for (final s in r.steps ?? const <ReportStep>[])
        RecordStep(s.action, s.input, s.rejected),
    ];
}

String _didNotRun(
  Object e,
  Report? found,
  Registered reg,
  LawRecord? record,
  int? seed,
) {
  final cause = e is ConfigurationError
      ? (e.where.any((w) => w.startsWith('law '))
              ? e
              : e.within('law ${reg.name}'))
          .message
      : '$e';
  if (record != null) {
    record
      ..state = 'did not run'
      ..cause = cause;
    if (found != null) {
      record.runs = found.runs;
      _failureFields(record, found);
    }
  }
  final text = seed != null && (found != null || e is HookError)
      ? hookFailureText(cause, seed, found)
      : cause;
  // Later laws under the command do not start.
  if (e is HookError && reg.dir != null) _writeStop(reg.dir!, reg.name, text);
  return text;
}

LawTestError _recordError(String law, Object e) =>
    LawTestError('lexlegis: record error: law $law: ${describeThrown(e)}');

/// The name of the law in the stop file of the report directory, or null if there is no stop file.
/// An empty file counts as a stop file: its writer did not finish.
String? _readStop(String dir, String law) {
  try {
    return File('$dir/stop').readAsStringSync();
  } on PathNotFoundException {
    return null;
  } on FileSystemException catch (e) {
    throw _recordError(law, e);
  }
}

/// Creates the stop file with the law name. The first writer wins: an existing file means that another law won.
void _writeStop(String dir, String law, String text) {
  final file = File('$dir/stop');
  try {
    file.createSync(exclusive: true);
  } on PathExistsException {
    return;
  } on FileSystemException catch (e) {
    throw LawTestError('${_recordError(law, e).message}\n$text');
  }
  try {
    file.writeAsStringSync(law);
  } on FileSystemException catch (e) {
    throw LawTestError('${_recordError(law, e).message}\n$text');
  }
}

/// Writes the record. A new file is created with `exclusive`. Otherwise the record goes to a temporary file that is
/// renamed over the file, so no reader sees a part of a record. The directory of the command has mode 0700.
void _write(String path, LawRecord record, {bool exclusive = false}) {
  try {
    final text = jsonEncode(record.toJson());
    if (exclusive) {
      File(path)
        ..createSync(exclusive: true)
        ..writeAsStringSync(text, flush: true);
    } else {
      File('$path.tmp').writeAsStringSync(text, flush: true);
      File('$path.tmp').renameSync(path);
    }
  } on FileSystemException catch (e) {
    throw _recordError(record.law, e);
  }
}
