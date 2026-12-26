import 'package:lexlegis/src/escape.dart';
import 'package:test/test.dart' hide escape;

void main() {
  test('plain text stays as it is', () {
    expect(escape('balance is -1 é 日本'), 'balance is -1 é 日本');
  });

  test('a control character becomes \\xHH', () {
    expect(escape('a\x00b\x1bc\x7f'), r'a\x00b\x1bc\x7f');
    expect(escape('a\r\nb'), r'a\x0d\x0ab');
  });

  test('a line break stays only with lines: true', () {
    expect(escape('a\nb', lines: true), 'a\nb');
    expect(escape('a\r\nb', lines: true), 'a\\x0d\nb');
  });

  test('a format character becomes \\uHHHH', () {
    expect(escape('a\u200bb\u202ec'), r'a\u200bb\u202ec');
    expect(escape('\u00ad'), r'\xad');
  });

  test('a lone surrogate is escaped, a valid pair is kept', () {
    expect(escape('a${String.fromCharCode(0xD800)}b'), r'a\ud800b');
    expect(escape('\u{1F600}'), '\u{1F600}');
  });

  test('a format character outside the BMP is escaped by UTF-16 unit', () {
    expect(escape('\u{E0001}'), r'\udb40\udc01');
  });
}
