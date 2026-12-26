import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'decide.dart';

const _stderrLimit = 1 << 16;

/// The time that a child gets after SIGTERM, before it gets SIGKILL.
const killGrace = Duration(seconds: 5);

/// A second signal that comes this long after the first one kills the child at once.
const _repeatAfter = Duration(milliseconds: 500);

/// The time that the command waits for the output pipes after the child ended on a stop. A grandchild can keep a pipe open.
const _pipeWait = Duration(seconds: 1);

/// Runs `dart test` on the law files and reads its JSON events (the protocol of `package:test`).
///
/// `env` is the whole environment of the child. `config` is an empty configuration file: it replaces `dart_test.yaml`,
/// so that no tag filter, skip or retry setting hides a law. Throws a `ProcessException` if the runner cannot start.
///
/// The run stops early at `limit` and at the first of `signals`: the child gets SIGTERM, and SIGKILL after `grace`. A
/// second signal after 500 ms gives SIGKILL at once and sets `forced`. The result then holds the reason in `stopped`.
/// Dart has no process group API, so a grandchild of project code can stay alive.
Future<RunnerResult> runDartTest(
  List<String> files,
  String cwd,
  Map<String, String> env,
  String config, {
  Duration? limit,
  Stream<ProcessSignal>? signals,
  Duration grace = killGrace,
}) async {
  final p = await Process.start(
    Platform.resolvedExecutable,
    [
      'test',
      '--reporter=json',
      '-j',
      '1',
      '--no-retry',
      '--configuration=$config',
      ...files,
    ],
    workingDirectory: cwd,
    environment: env,
    includeParentEnvironment: false,
  );
  // Read standard error to the end, so a full pipe cannot block the child.
  final err = StringBuffer();
  final errDone = p.stderr.transform(utf8.decoder).forEach((s) {
    if (err.length < _stderrLimit) err.write(s);
  });
  final events = <Map<String, Object?>>[];
  final outDone = p.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .forEach((line) {
    // Output of project code can sit between the events. A line that is not an event is ignored.
    try {
      final v = jsonDecode(line);
      if (v is Map<String, Object?>) events.add(v);
    } on FormatException {
      return;
    }
  });
  String? stopped;
  var forced = false;
  Timer? killer;
  void stop(String why, {bool hard = false}) {
    stopped ??= why;
    if (hard) {
      forced = true;
      p.kill(ProcessSignal.sigkill);
    } else if (killer == null) {
      p.kill();
      killer = Timer(grace, () => p.kill(ProcessSignal.sigkill));
    }
  }

  final timer = limit == null
      ? null
      : Timer(
          limit,
          () => stop(
              'the time limit of ${limit.inSeconds} seconds ended the run'),
        );
  DateTime? firstSignal;
  final sub = signals?.listen((s) {
    final now = DateTime.now();
    final first = firstSignal;
    if (first == null) {
      firstSignal = now;
      stop('the command received $s and stopped the run');
    } else if (now.difference(first) >= _repeatAfter) {
      stop(stopped!, hard: true);
    }
  });
  final code = await p.exitCode;
  timer?.cancel();
  killer?.cancel();
  await sub?.cancel();
  final pipes = Future.wait([errDone, outDone]);
  if (stopped == null) {
    await pipes;
  } else {
    await pipes.timeout(_pipeWait, onTimeout: () => []);
  }
  return readEvents(events, code, '$err', stopped: stopped, forced: forced);
}

/// The result of a run, from its events.
RunnerResult readEvents(
  List<Map<String, Object?>> events,
  int exitCode,
  String stderr, {
  String? stopped,
  bool forced = false,
}) {
  final suites = <Object?, String>{};
  final starts = <Object?, Map<String, Object?>>{};
  final errors = <Object?, StringBuffer>{};
  final tests = <Reported>[];
  final failedFiles = <FailedFile>[];
  final outside = <String>[];
  var done = false;
  for (final e in events) {
    switch (e['type']) {
      case 'suite':
        final s = e['suite'];
        if (s is Map<String, Object?>) suites[s['id']] = '${s['path']}';
      case 'testStart':
        final t = e['test'];
        if (t is Map<String, Object?>) starts[t['id']] = t;
      case 'error':
        (errors[e['testID']] ??= StringBuffer())
          ..writeln(e['error'])
          ..write(e['stackTrace']);
      case 'done':
        done = true;
      case 'testDone':
        final t = starts[e['testID']];
        if (t == null) continue;
        final name = '${t['name']}';
        final ok = e['result'] == 'success';
        final text = errors[e['testID']]?.toString().trim();
        if (name.startsWith('loading ')) {
          // A loading test that succeeds is hidden. Any other result is a file that did not load.
          if (!ok) failedFiles.add(FailedFile(name.substring(8), text ?? ''));
        } else if (e['hidden'] == true) {
          // A setUpAll or a tearDownAll that failed.
          if (!ok) outside.add(text ?? name);
        } else {
          tests.add(Reported(
            suites[t['suiteID']] ?? '',
            name,
            e['skipped'] == true ? 'skipped' : (ok ? 'passed' : 'failed'),
            error: text,
            retried: e['retried'] == true,
          ));
        }
    }
  }
  return RunnerResult(
    tests,
    failedFiles: failedFiles,
    errors: outside,
    done: done,
    exitCode: exitCode,
    stderr: stderr.trim(),
    stopped: stopped,
    forced: forced,
  );
}
