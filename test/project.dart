import 'dart:io';

import 'package:lexlegis/src/cli/command.dart';
import 'package:test/test.dart';

/// A law class that passes or fails as the body says. The class name `<Name>Law` gives the law name.
String law(
  String name, {
  String fields = '',
  String actions = "[action('go', {}, (a) {})]",
  String given = '',
  String check = "c.verify(true, 'ok');",
  String hooks = '',
}) =>
    '''
import 'dart:io';

import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/test.dart';

class ${name}Law extends Law {
  $fields
  @override
  void given() {
    $given
  }

  @override
  List<Action> actions() => $actions;

  @override
  void check(C c) {
    $check
  }

  $hooks
}

void main() {
  lawTest(() => ${name}Law());
}
''';

const aPasses = 'APasses';

/// Fails when the counter reaches 3.
String aFails({String name = 'AFails'}) => law(
      name,
      fields: 'var n = 0;',
      actions: "[action('bump', {}, (a) => n++)]",
      check: "c.verify(n < 3, 'n is \$n');",
    );

const touchesMarker = "File('ran.txt').writeAsStringSync('ran');";

class Result {
  Result(this.code, this.out, this.err);
  final int code;
  final String out;
  final String err;
}

class Project {
  Project(Map<String, String> files) {
    final base = Directory('${Directory.current.path}/.dart_tool/cases')
      ..createSync(recursive: true);
    dir = base.createTempSync('p-');
    addTearDown(() => dir.deleteSync(recursive: true));
    files.forEach(write);
  }
  late final Directory dir;

  void write(String rel, String text) {
    File('${dir.path}/$rel')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  String? read(String rel) {
    final f = File('${dir.path}/$rel');
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  /// Runs the command in process. LEXLEGIS_SEED is 1 unless `seeded` is false (the library then chooses a seed) or `env`
  /// sets it. The seed of the outer process is never passed on.
  Future<Result> run(List<String> args,
      {Map<String, String> env = const {},
      bool seeded = true,
      Stream<ProcessSignal>? signals}) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runCommand(
      args,
      out,
      err,
      _env(seeded, env),
      dir.path,
      signals: signals,
    );
    return Result(code, '$out', '$err');
  }

  /// Starts `dart bin/lexlegis.dart` as one process, so that a signal reaches the command itself.
  Future<Process> start(List<String> args) => Process.start(
        Platform.resolvedExecutable,
        ['${Directory.current.path}/bin/lexlegis.dart', ...args],
        workingDirectory: dir.path,
        environment: _env(true, const {}),
        includeParentEnvironment: false,
      );

  /// Runs `dart run bin/lexlegis.dart` as a process, so the exit code and the streams are those of the real command.
  Future<Result> spawn(List<String> args,
      {Map<String, String> env = const {}, bool seeded = true}) async {
    final p = await Process.run(
      Platform.resolvedExecutable,
      ['run', '${Directory.current.path}/bin/lexlegis.dart', ...args],
      workingDirectory: dir.path,
      environment: _env(seeded, env),
      includeParentEnvironment: false,
    );
    return Result(p.exitCode, '${p.stdout}', '${p.stderr}');
  }
}

Map<String, String> _env(bool seeded, Map<String, String> env) => {
      for (final e in Platform.environment.entries)
        if (e.key != 'LEXLEGIS_SEED') e.key: e.value,
      if (seeded) 'LEXLEGIS_SEED': '1',
      ...env,
    };
