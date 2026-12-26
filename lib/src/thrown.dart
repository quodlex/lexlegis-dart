const _unshown = '(value cannot be shown)';

/// A short text of a wrong value for a configuration error message. Never throws.
String show(Object? v) {
  try {
    return switch (v) {
      null => 'null',
      String s => _quote(s),
      num() || bool() => '$v',
      Function() => 'a function',
      Future() => 'a future',
      List() => 'a list',
      Set() => 'a set',
      Map() => 'a map',
      _ => 'an object (${v.runtimeType})',
    };
  } catch (_) {
    return _unshown;
  }
}

String _quote(String s) =>
    '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

/// `<type>: <text>` of a thrown value. Never throws.
String describeThrown(Object? v, [String unshown = _unshown]) {
  var type = 'Object';
  try {
    type = '${v.runtimeType}';
    final text = '$v';
    return '$type: ${text.startsWith('$type: ') ? text.substring(type.length + 2) : text}';
  } catch (_) {
    return '$type: $unshown';
  }
}

/// The text of a hook failure for a value that cannot become text.
const noText = 'the value could not be converted to text';

/// The type of a thrown value, as `runtimeType.toString()`. Never throws.
String typeName(Object? v) {
  try {
    return '${v.runtimeType}';
  } catch (_) {
    return '<unreadable>';
  }
}

/// A failed verification: an `AssertionError`, or a `TestFailure` of package:test (matched by name, so the core
/// does not import it).
bool isFailedVerification(Object v) =>
    v is AssertionError || typeName(v) == 'TestFailure';

/// The message of a failed verification that a check threw, or `check failed` if it has none. Never throws.
String assertionMessage(Object v) {
  try {
    final Object? m = v is AssertionError ? v.message : (v as dynamic).message;
    final text = m == null ? '' : '$m';
    return text.isEmpty ? 'check failed' : text;
  } catch (_) {
    return _unshown;
  }
}
