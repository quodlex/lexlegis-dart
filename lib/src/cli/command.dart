import 'dart:io';
import 'dart:math';

import '../escape.dart';
import '../record.dart';
import '../thrown.dart';
import 'args.dart';
import 'decide.dart';
import 'discover.dart';
import 'json.dart';
import 'runner.dart';
import 'text.dart';

const _year = 365 * 24 * 60 * 60;

/// A cause on standard error, escaped, with each further line indented, then the runner error as it is.
void _writeCause(StringSink err, Cause c) {
  err.writeln(
      'lexlegis: ${escape(c.text, lines: true).replaceAll('\n', '\n  ')}');
  final raw = c.raw;
  if (raw != null && raw.isNotEmpty) err.writeln(raw);
}

/// The `.json` files of the report directory, parsed and checked. The command reads no other file.
List<ReadRecord> _readRecords(Directory dir) => [
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.json')) _read(f),
    ];

ReadRecord _read(File f) {
  final name = f.path.substring(f.parent.path.length + 1);
  try {
    return ReadRecord.ok(name, parseRecord(f.readAsStringSync()));
  } on FormatException catch (e) {
    return ReadRecord.bad(name, e.message);
  } on FileSystemException catch (e) {
    return ReadRecord.bad(name, e.message);
  }
}

String _absolute(String cwd, String path) =>
    Uri.file(path.startsWith('/') ? path : '$cwd/$path')
        .normalizePath()
        .toFilePath();

/// The `lexlegis` command. `env` is the environment of this process. The test process gets a copy of it with the
/// internal values set. Returns the exit code: 0 all laws passed, 1 a law failed, 2 the laws did not run.
///
/// `signals` holds the SIGINT and SIGTERM of the process. The first one stops the run, and a second one after 500 ms
/// kills the child at once and gives no report. The temporary directory is removed in each case.
Future<int> runCommand(
  List<String> args,
  StringSink stdout,
  StringSink stderr,
  Map<String, String> env,
  String cwd, {
  Stream<ProcessSignal>? signals,
}) async {
  try {
    return await _command(args, stdout, stderr, env, cwd, signals);
  } catch (e, st) {
    // Exit code 1 means that a law failed, so any other failure gives 2.
    _writeCause(
        stderr, Cause('the command failed', '${describeThrown(e)}\n$st'));
    return 2;
  }
}

Future<int> _command(
  List<String> args,
  StringSink stdout,
  StringSink stderr,
  Map<String, String> env,
  String cwd,
  Stream<ProcessSignal>? signals,
) async {
  int stop(String text) {
    _writeCause(stderr, Cause(escape(text)));
    return 2;
  }

  final Options o;
  try {
    o = parseOptions(args);
  } on UsageError catch (e) {
    stderr.writeln('lexlegis: ${escape(e.message)}\n$usage');
    return 2;
  }
  final json = o.json == null ? null : _absolute(cwd, o.json!);
  if (json != null) {
    final why = clearJsonPath(json);
    if (why != null) return stop(why);
  }
  final List<String> files;
  try {
    files = findLawFiles(cwd);
  } on DiscoverError catch (e) {
    return stop(e.message);
  }
  if (files.isEmpty) {
    return stop(
      'no law file in laws/. A law file is under laws/ and ends in _test.dart',
    );
  }

  // The records can hold secrets: the directory has mode 0700, and it is removed at the end.
  final dir = Directory.systemTemp.createTempSync('lexlegis-');
  try {
    final config = File('${dir.path}/config.yaml')..writeAsStringSync('');
    final childEnv = {...env}
      ..remove('LEXLEGIS_LAW')
      ..['LEXLEGIS_REPORT_DIR'] = dir.path;
    if (o.law != null) childEnv['LEXLEGIS_LAW'] = o.law!;
    final RunnerResult run;
    try {
      run = await runDartTest(
        files,
        cwd,
        childEnv,
        config.path,
        // A larger limit than a year is no limit, and it keeps the duration inside 64 bits.
        limit: o.timeout == 0 ? null : Duration(seconds: min(o.timeout, _year)),
        signals: signals,
      );
    } on ProcessException catch (e) {
      _writeCause(stderr, Cause('the runner cannot start', e.toString()));
      return 2;
    }
    if (run.forced) return 2;
    final d = decide(
      cwd: cwd,
      lawFiles: files,
      run: run,
      records: _readRecords(dir),
      law: o.law,
    );
    var code = d.code;
    if (code != 2 && json != null) {
      final why = writeJson(json, jsonReport(d.laws));
      if (why != null) {
        d.causes.add(Cause(escape(why)));
        code = 2;
      }
    }
    stdout.write(textReport(d.laws, code));
    for (final c in d.causes) {
      _writeCause(stderr, c);
    }
    return code;
  } finally {
    dir.deleteSync(recursive: true);
  }
}
