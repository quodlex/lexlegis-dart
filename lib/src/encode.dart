import 'dart:convert';

const _maxDepth = 10;
const _maxItems = 100;
const _maxValues = 10000;

String _text(String s) => jsonEncode(s);

class _Budget {
  int left = _maxValues;
}

/// The JSON text of an input value. The engine encodes each input before the call, so an action that changes
/// its argument does not change the report.
///
/// A list is an array and a map is an object. Any other object is `"[object <runtimeType>]"`. The code never
/// calls `toJson` or `toString` of the value. A double that is not finite is a string.
String encode(Object? value) => _encode(value, [], 1, _Budget());

String _encode(Object? v, List<Object> outer, int depth, _Budget budget) {
  if (budget.left-- <= 0) return _text('[more]');
  try {
    return switch (v) {
      null => 'null',
      bool() || int() => '$v',
      double() => v.isFinite ? '$v' : _text('$v'),
      String() => _text(v),
      Function() => _text('[function]'),
      List() || Map() => _container(v, outer, depth, budget),
      _ => _text('[object ${v.runtimeType}]'),
    };
  } catch (_) {
    return _text('[unreadable]');
  }
}

String _container(Object v, List<Object> outer, int depth, _Budget budget) {
  if (outer.any((o) => identical(o, v))) return _text('[cycle]');
  if (depth > _maxDepth) return _text('[deep]');
  final inner = [...outer, v];
  // A value that cannot be read makes only its own entry unreadable.
  String entry(Object? e) {
    try {
      return _encode(e, inner, depth + 1, budget);
    } catch (_) {
      return _text('[unreadable]');
    }
  }

  if (v is List) {
    final items = [for (final e in v.take(_maxItems)) entry(e)];
    if (v.length > _maxItems) {
      items.add(_text("[${v.length - _maxItems} more]"));
    }
    return '[${items.join(',')}]';
  }
  final map = v as Map<Object?, Object?>;
  final fields = [
    for (final e in map.entries.take(_maxItems))
      '${_text(_key(e.key))}:${entry(e.value)}',
  ];
  if (map.length > _maxItems) {
    fields.add(
      '${_text('[more]')}:${_text('[${map.length - _maxItems} more]')}',
    );
  }
  return '{${fields.join(',')}}';
}

String _key(Object? k) {
  if (k is String) return k;
  if (k == null || k is num || k is bool) return '$k';
  return '[object ${k.runtimeType}]';
}
