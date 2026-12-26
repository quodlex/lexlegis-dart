import 'dart:io';

/// A law file that cannot be read.
class DiscoverError implements Exception {
  DiscoverError(this.message);
  final String message;

  @override
  String toString() => message;
}

final _lawFile = RegExp(r'_test\.dart$');

/// The absolute paths of the law files under `<cwd>/laws`, in path order. A missing `laws/` gives none.
///
/// A folder is skipped if its name starts with `.` or is `packages`. A link to a folder is followed, and a folder
/// that was read before, as seen by its real path, is not read again. Throws if a broken link looks like a law file.
List<String> findLawFiles(String cwd) {
  final laws = '$cwd/laws';
  final found = <String>[];
  final seen = <String>{};
  void walk(String dir) {
    // A link loop, or a folder linked twice, is read once.
    final real = Directory(dir).resolveSymbolicLinksSync();
    if (!seen.add(real)) return;
    final entries = Directory(dir).listSync(followLinks: false)
      // Real folders before links, so a linked folder never hides the real one.
      ..sort((a, b) {
        final byLink = (a is Link ? 1 : 0) - (b is Link ? 1 : 0);
        return byLink != 0 ? byLink : a.path.compareTo(b.path);
      });
    for (final e in entries) {
      final name = e.path.substring(dir.length + 1);
      if (name.startsWith('.') || name == 'packages') continue;
      final isLaw = _lawFile.hasMatch(name);
      var type = FileSystemEntity.typeSync(e.path);
      if (type == FileSystemEntityType.notFound && e is Link) {
        if (!isLaw) continue;
        throw DiscoverError(
          'cannot read the law file ${e.path.substring(cwd.length + 1)}: the link points to nothing',
        );
      }
      if (type == FileSystemEntityType.directory) {
        walk(e.path);
      } else if (isLaw && type == FileSystemEntityType.file) {
        found.add(e.path);
      }
    }
  }

  if (FileSystemEntity.typeSync(laws) == FileSystemEntityType.directory) {
    walk(laws);
  }
  return found..sort();
}
