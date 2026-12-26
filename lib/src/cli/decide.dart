import '../escape.dart';
import '../record.dart';

// The exit code decision, over the tests that the runner reported and the records. Pure.

/// A test that the runner reported. `file` is the path of its suite, `name` the name of the test.
class Reported {
  const Reported(this.file, this.name, this.state,
      {this.error, this.retried = false});
  final String file;
  final String name;

  /// `passed`, `failed` or `skipped`.
  final String state;

  /// The runner error of a failed test, as the runner gives it.
  final String? error;
  final bool retried;
}

class FailedFile {
  const FailedFile(this.file, this.error);
  final String file;
  final String error;
}

/// What the runner reported.
class RunnerResult {
  const RunnerResult(
    this.tests, {
    this.failedFiles = const [],
    this.errors = const [],
    this.done = true,
    this.exitCode = 0,
    this.stderr = '',
    this.stopped,
    this.forced = false,
  });
  final List<Reported> tests;

  /// Files that failed to load, with the runner error.
  final List<FailedFile> failedFiles;

  /// Errors outside any test or file, as the runner gives them.
  final List<String> errors;

  /// The runner sent its final event.
  final bool done;
  final int exitCode;
  final String stderr;

  /// Why the command stopped the run before its end: the time limit or a signal.
  final String? stopped;

  /// A second signal killed the child at once. The command then prints no report.
  final bool forced;
}

/// A record file of the report directory: the record, or why it cannot be read.
class ReadRecord {
  const ReadRecord.ok(this.path, LawRecord this.record) : error = null;
  const ReadRecord.bad(this.path, String this.error) : record = null;
  final String path;
  final LawRecord? record;
  final String? error;
}

/// A reason for exit code 2. `text` is lexlegis text, `raw` a runner error that the command relays as it is.
class Cause {
  const Cause(this.text, [this.raw]);
  final String text;
  final String? raw;
}

class Decision {
  const Decision(this.code, this.causes, this.laws);
  final int code;
  final List<Cause> causes;

  /// The selected laws with a readable record, in name order, without `filtered` records. A law whose name is not
  /// unique is listed only if it holds a failure.
  final List<LawRecord> laws;
}

String _show(String cwd, String file) {
  final rel = file.startsWith('$cwd/') ? file.substring(cwd.length + 1) : file;
  return escape(rel);
}

Cause _rawOf(String text, String? raw) =>
    Cause(text, raw == null || raw.isEmpty ? null : raw);

/// The exit code: 2 wins, and 0 needs one or more selected records that all passed.
Decision decide({
  required String cwd,
  required List<String> lawFiles,
  required RunnerResult run,
  required List<ReadRecord> records,
  String? law,
}) {
  final causes = <Cause>[];
  final all = <LawRecord>[];
  for (final r in records) {
    if (r.record == null) {
      causes.add(Cause(
          'the record ${escape(r.path)} cannot be read: ${escape(r.error!)}'));
    } else {
      all.add(r.record!);
    }
  }

  final names = <String, List<LawRecord>>{};
  for (final r in all) {
    (names[r.law] ??= []).add(r);
  }
  // A duplicate of a law that --law did not select is not a cause: the exit code covers only the selected law.
  for (final e in names.entries) {
    if (e.value.length > 1 && (law == null || law == e.key)) {
      causes.add(Cause(
        'law ${escape(e.key)} has ${e.value.length} lawTest calls, a law name must be unique',
      ));
    }
  }

  final reported = {for (final t in run.tests) t.name};
  for (final r in all) {
    final name = escape(r.law);
    final seed = r.seed == null ? '' : ', seed ${r.seed}';
    switch (r.state) {
      case 'registered':
        causes
            .add(Cause('law $name was registered, but its test did not start'));
      case 'started':
        causes.add(Cause(
          'law $name did not finish$seed: the test process ended or the runner stopped the test before the law finished',
        ));
      case 'did not run':
        causes.add(Cause(
            'law $name did not run: ${escape(r.cause ?? '', lines: true)}'));
    }
    if (const {'passed', 'failed', 'did not run'}.contains(r.state) &&
        !reported.contains(r.law)) {
      causes.add(
          Cause('law $name names test $name, which the runner did not report'));
    }
  }

  for (final t in run.tests) {
    final own = names[t.name] ?? const [];
    final name = 'test ${escape(t.name)} in ${_show(cwd, t.file)}';
    if (t.retried) {
      causes.add(Cause('$name was retried, and a law must run once'));
    }
    if (t.state == 'skipped') {
      causes.add(Cause(
          '$name was skipped. A skipped law did not run, and laws/ must hold no other test'));
    } else if (own.isEmpty) {
      causes.add(_rawOf(
        '$name ${t.state} and has no record. It is not a law, and laws/ must hold no other test',
        t.error,
      ));
    } else if (t.state == 'failed' &&
        own.every((r) => r.state == 'passed' || r.state == 'filtered')) {
      causes.add(_rawOf(
          '$name failed, and no failed law record explains it', t.error));
    }
  }

  for (final f in run.failedFiles) {
    causes.add(_rawOf(
      'the law file ${_show(cwd, f.file)} failed to load, or the runner reported an error outside a test',
      f.error,
    ));
  }
  for (final e in run.errors) {
    causes.add(_rawOf('the runner reported an error outside a test', e));
  }
  // With --law, a file whose laws are all filtered reports no test, so this check needs the full run.
  if (law == null) {
    final seen = {
      for (final t in run.tests) t.file,
      for (final f in run.failedFiles) f.file,
    };
    for (final f in lawFiles) {
      if (!seen.contains(f)) {
        causes.add(Cause(
            'the law file ${_show(cwd, f)} has no test that the runner reported'));
      }
    }
  }

  final stopped = run.stopped;
  if (stopped != null) {
    causes.add(Cause(stopped));
  } else if (!run.done) {
    causes.add(_rawOf(
      'the runner ended with code ${run.exitCode} and did not report the end of the run',
      run.stderr,
    ));
  } else if (run.exitCode != 0 &&
      run.tests.every((t) => t.state != 'failed') &&
      run.failedFiles.isEmpty &&
      run.errors.isEmpty) {
    causes
        .add(_rawOf('the runner exited with code ${run.exitCode}', run.stderr));
  }

  final selected = all
      .where((r) => law == null ? r.state != 'filtered' : r.law == law)
      .toList()
    ..sort((a, b) => a.law.compareTo(b.law));
  if (selected.isEmpty) {
    if (law == null) {
      causes.add(const Cause('no record of a law exists'));
    } else {
      final known = (all.map((r) => r.law).toSet().toList()..sort());
      causes.add(Cause(
        '--law=${escape(law)} matches no law. Known laws: ${known.isEmpty ? 'none' : known.map(escape).join(', ')}',
      ));
    }
  }
  // A law whose name is not unique is not listed as passed. A failure it found stays, with its seed.
  final laws = [
    for (final r in selected)
      if (r.state != 'filtered' &&
          (names[r.law]!.length == 1 || r.reason != null))
        r,
  ];
  if (causes.isNotEmpty) return Decision(2, causes, laws);
  return Decision(laws.any((r) => r.state == 'failed') ? 1 : 0, causes, laws);
}
