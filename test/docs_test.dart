import 'dart:io';

import 'package:test/test.dart';

String guide(String name) => File('doc/guide/$name.md').readAsStringSync();

void main() {
  test('the limits guide covers the nine cases of the specification', () {
    final text = guide('limits');
    for (final part in [
      'The test process ends before the report',
      'The runner runs laws without the command',
      'The runner skips a law without a signal',
      'The tool fails to build or start the command',
      'A hook reports an error only through a state',
      'The runner cannot stop other laws after a hook failure',
      'The runner never gives a law to the library',
      'Project code imitates or changes the runner output',
      'Output of project code looks like the end of a test run',
      '255',
      'secrets',
    ]) {
      expect(text, contains(part));
    }
  });

  test('the verification guide defines a verification', () {
    final text = guide('verification');
    for (final part in [
      'c.verify(true, message)',
      'AssertionError',
      'TestFailure',
      'A passing `expect` is not a verification',
    ]) {
      expect(text, contains(part));
    }
  });

  test('the reset guide says what a reset does not undo', () {
    expect(guide('reset'), contains('does not undo'));
  });

  test('the law protection guide names the host rules and the protected files',
      () {
    final text = guide('law-protection');
    for (final part in [
      'not the author',
      'Dismiss earlier approvals',
      'allow no bypass',
      'A local git hook does not meet the requirement',
      '/laws/',
      '/pubspec.yaml',
      '/pubspec.lock',
      '/dart_test.yaml',
      '/.github/',
      'dart run lexlegis',
    ]) {
      expect(text, contains(part));
    }
  });

  test('the protection files cover the three protected groups', () {
    for (final f in [
      'doc/guide/protection/CODEOWNERS',
      '.github/CODEOWNERS',
    ]) {
      final text = File(f).readAsStringSync();
      for (final path in [
        '/laws/',
        '/pubspec.yaml',
        '/pubspec.lock',
        '/dart_test.yaml',
        '/.github/'
      ]) {
        expect(text, contains(path), reason: f);
      }
    }
    final job = File('doc/guide/protection/laws.yml').readAsStringSync();
    expect(job, contains('dart run lexlegis'));
    expect(job, contains('laws:'));
  });

  test('the documentation index lists each guide', () {
    final index = File('doc/documentation_index.md').readAsStringSync();
    for (final g in ['limits', 'verification', 'reset', 'law-protection']) {
      expect(index, contains('guide/$g.md'));
    }
  });
}
