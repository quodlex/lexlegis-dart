import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../record.dart';

/// The JSON report in the shape of the specification. `laws` are passed or failed records, in name order.
String jsonReport(List<LawRecord> laws) {
  final out = {
    'spec': '0.1',
    'laws': [
      for (final r in laws)
        {
          'name': r.law,
          'status': r.state,
          if (r.state == 'failed') ...{
            'reason': r.reason,
            'message': r.message,
          },
          // A seed is at most 2^63 - 1, so a VM integer keeps every digit.
          'seed': int.parse(r.seed ?? '0'),
          'runs': r.runs,
          if (r.state == 'failed')
            'steps': [
              for (final s in r.steps ?? const <RecordStep>[])
                {
                  'action': s.action,
                  'input': {
                    for (final e in s.input.entries) e.key: jsonDecode(e.value),
                  },
                  'rejected': s.rejected,
                },
            ],
        },
    ],
  };
  return '${const JsonEncoder.withIndent('  ').convert(out)}\n';
}

const _maxReport = 1 << 20;

bool _isReport(String path) {
  try {
    if (File(path).lengthSync() > _maxReport) return false;
    final v = jsonDecode(File(path).readAsStringSync());
    return v is Map<String, Object?> &&
        v.length == 2 &&
        v['spec'] is String &&
        v['laws'] is List<Object?>;
  } on FormatException {
    return false;
  }
}

String _dirOf(String path) => path.substring(0, path.lastIndexOf('/'));
String _baseOf(String path) => path.substring(path.lastIndexOf('/') + 1);

String _rand() {
  final r = Random.secure();
  return List.generate(
      4, (_) => r.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')).join();
}

/// Prepares the `--json` path before any law runs: removes a lexlegis report there and checks that the directory
/// accepts a file. Returns why the command must stop, or null. Any other file stays.
///
/// `path` is absolute. A link at the path counts as another file, also a broken link.
String? clearJsonPath(String path) {
  final dir = _dirOf(path);
  if (FileSystemEntity.typeSync(dir) != FileSystemEntityType.directory) {
    return 'the directory of --json=$path is missing or not a directory';
  }
  // `dart:io` has no `access`, so a probe file shows if the directory accepts a file.
  final probe = File('$dir/.lexlegis-probe-${_rand()}');
  try {
    probe.createSync(exclusive: true);
    probe.deleteSync();
  } on FileSystemException catch (e) {
    return 'the directory of --json=$path does not accept a file: ${e.osError?.message ?? e.message}';
  }
  final keep =
      '--json=$path holds something that is not a lexlegis report, so the command keeps it and runs no law';
  switch (FileSystemEntity.typeSync(path, followLinks: false)) {
    case FileSystemEntityType.notFound:
      return null;
    case FileSystemEntityType.file:
      if (!_isReport(path)) return keep;
      try {
        File(path).deleteSync();
      } on FileSystemException catch (e) {
        return 'cannot remove the old report at --json=$path: ${e.message}';
      }
      return null;
    default:
      return keep;
  }
}

/// Writes the report with mode 0600 to a temporary file and links it at the path, so no partial file remains and a
/// file that appeared at the path while the laws ran stays. `dart:io` has no hard link, so this runs `ln`.
/// Returns an error message or null.
String? writeJson(String path, String text) {
  final tmp = '${_dirOf(path)}/.${_baseOf(path)}.${_rand()}.tmp';
  try {
    File(tmp).createSync(exclusive: true);
    final chmod = Process.runSync('chmod', ['600', '--', tmp]);
    if (chmod.exitCode != 0) return 'cannot write --json=$path: chmod failed';
    File(tmp).writeAsStringSync(text, flush: true);
    // `ln` fails if the path exists. `--` stops a path that starts with `-` from being an option.
    final ln = Process.runSync('ln', ['--', tmp, path]);
    if (ln.exitCode == 0) return null;
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      return '--json=$path appeared while the laws ran, so the command keeps it and writes no report';
    }
    return 'cannot write --json=$path: ${'${ln.stderr}'.trim()}';
  } on FileSystemException catch (e) {
    return 'cannot write --json=$path: ${e.osError?.message ?? e.message}';
  } on ProcessException catch (e) {
    return 'cannot write --json=$path: ${e.message}';
  } finally {
    try {
      File(tmp).deleteSync();
    } on FileSystemException {
      // The temporary file was not created.
    }
  }
}
