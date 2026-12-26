import 'dart:io';

import 'package:lexlegis/src/cli/discover.dart';
import 'package:test/test.dart';

late Directory root;

void file(String rel) {
  final f = File('${root.path}/$rel')..createSync(recursive: true);
  f.writeAsStringSync('void main() {}');
}

List<String> found() => findLawFiles(root.path)
    .map((f) => f.substring(root.path.length + 1))
    .toList();

void main() {
  setUp(() {
    root = Directory.systemTemp.createTempSync('lexlegis-discover-');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  test('a missing laws directory, or an empty one, gives no file', () {
    expect(found(), isEmpty);
    Directory('${root.path}/laws').createSync();
    expect(found(), isEmpty);
  });

  test('law files end in _test.dart, are found at any depth and are sorted',
      () {
    for (final f in [
      'laws/z_test.dart',
      'laws/a_test.dart',
      'laws/sub/deep/m_test.dart',
      'laws/sub/helper.dart',
      'laws/notes_test.dart.bak',
      'laws/x.test.dart',
      'src/other_test.dart',
    ]) {
      file(f);
    }
    expect(found(), [
      'laws/a_test.dart',
      'laws/sub/deep/m_test.dart',
      'laws/z_test.dart',
    ]);
  });

  test('hidden folders, .dart_tool and packages are skipped', () {
    for (final f in [
      'laws/ok_test.dart',
      'laws/.hidden/a_test.dart',
      'laws/.dart_tool/b_test.dart',
      'laws/packages/c_test.dart',
      'laws/sub/.d/e_test.dart',
      'laws/.dotfile_test.dart',
    ]) {
      file(f);
    }
    expect(found(), ['laws/ok_test.dart']);
  });

  test('a linked folder is followed once, and a link loop ends', () {
    file('laws/sub/b_test.dart');
    Link('${root.path}/laws/link').createSync('${root.path}/laws/sub');
    Link('${root.path}/laws/sub/loop').createSync('${root.path}/laws');
    expect(found(), ['laws/sub/b_test.dart']);
  });

  test('a linked file is a law file', () {
    file('elsewhere/a_test.dart');
    Directory('${root.path}/laws').createSync();
    Link('${root.path}/laws/a_test.dart')
        .createSync('${root.path}/elsewhere/a_test.dart');
    expect(found(), ['laws/a_test.dart']);
  });

  test(
      'a broken link that looks like a law file is an error, other broken links are not',
      () {
    Directory('${root.path}/laws').createSync();
    Link('${root.path}/laws/old').createSync('${root.path}/nowhere');
    expect(found(), isEmpty);
    Link('${root.path}/laws/gone_test.dart').createSync('${root.path}/nowhere');
    expect(
      () => findLawFiles(root.path),
      throwsA(
        isA<Exception>().having((e) => '$e', 'text',
            contains('cannot read the law file laws/gone_test.dart')),
      ),
    );
  });
}
