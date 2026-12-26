final _unsafe = RegExp(r'[\p{Cc}\p{Cf}\p{Cs}]', unicode: true);

String _hex(int unit) => unit < 0x100
    ? '\\x${unit.toRadixString(16).padLeft(2, '0')}'
    : '\\u${unit.toRadixString(16).padLeft(4, '0')}';

/// Escapes each control (`Cc`) and format (`Cf`) character and each lone surrogate: `\xHH` below U+0100, otherwise
/// `\uHHHH` for each UTF-16 unit. With `lines`, a line break (`\n`) stays.
///
/// The core and the command print text from a law only through this function, so it can never act on a terminal.
String escape(String text, {bool lines = false}) =>
    text.replaceAllMapped(_unsafe, (m) {
      final ch = m[0]!;
      if (lines && ch == '\n') return ch;
      return ch.codeUnits.map(_hex).join();
    });
