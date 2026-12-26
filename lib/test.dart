/// The test runner entry point of lexlegis. Only this library imports `package:test`.
library;

import 'dart:io';

import 'package:test/test.dart';

import 'lexlegis.dart' show Law;
import 'src/lawtest.dart';

/// Registers one law as a test with the name of the law. Call it from `main()` in a file `laws/**/*_test.dart`.
///
/// `factory` must return a new object of the same class each time, so no state passes from one run to the next.
/// Under `dart run lexlegis` a law that `--law` did not select registers no test.
void lawTest(Law Function() factory) {
  final env = Platform.environment;
  final reg = register(factory, env);
  if (!reg.selected) return;
  // A law can run for longer than the default limit of 30 seconds of the runner. The command has its own limit.
  test(reg.name, () => runTest(factory, reg, env), timeout: Timeout.none);
}
