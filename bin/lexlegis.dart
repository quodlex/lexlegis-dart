import 'dart:async';
import 'dart:io';

import 'package:lexlegis/src/cli/command.dart';

Future<void> main(List<String> args) async {
  // Exit code 1 means that a law failed, so a stray exit gives 2.
  exitCode = 2;
  // The first SIGINT or SIGTERM stops the run, and the command still prints a report and exits with 2.
  // The stream buffers a signal that comes before the command listens.
  final signals = StreamController<ProcessSignal>();
  for (final s in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    s.watch().listen(signals.add);
  }
  final code = await runCommand(
    args,
    stdout,
    stderr,
    Platform.environment,
    Directory.current.path,
    signals: signals.stream,
  );
  // A pipe is asynchronous, so exit only after both streams flush, or the end of the report is lost.
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
