import 'dart:convert';

import 'package:lexlegis/src/encode.dart';
import 'package:test/test.dart';

class Point {
  int x = 1;
}

class Tricky {
  @override
  String toString() => throw StateError('no');
  Object toJson() => throw StateError('no');
}

class BadType {
  @override
  Type get runtimeType => throw StateError('no');
}

void main() {
  test('the mapping of scalars, lists and maps', () {
    final table = <(Object?, String)>[
      (null, 'null'),
      (true, 'true'),
      (false, 'false'),
      ('<a&b>', '"<a&b>"'),
      ('', '""'),
      ('a\u001bb', r'"a\u001bb"'),
      ('x\u{1F600}', '"x\u{1F600}"'),
      (7, '7'),
      (-3, '-3'),
      (9223372036854775807, '9223372036854775807'),
      (-9223372036854775808, '-9223372036854775808'),
      (1.5, '1.5'),
      (1.0, '1.0'),
      (-0.0, '-0.0'),
      (1e21, '1e+21'),
      (double.nan, '"NaN"'),
      (double.infinity, '"Infinity"'),
      (double.negativeInfinity, '"-Infinity"'),
      (
        [
          1,
          [2, 'x'],
        ],
        '[1,[2,"x"]]',
      ),
      (<Object?>[], '[]'),
      (
        {
          'b': 1,
          'a': [true],
        },
        '{"b":1,"a":[true]}',
      ),
      ({2: 'two', 'b': 'b'}, '{"2":"two","b":"b"}'),
      ({null: 1}, '{"null":1}'),
      ({Point(): 1}, '{"[object Point]":1}'),
      (Point(), '"[object Point]"'),
      (() => 1, '"[function]"'),
      ({'f': () => 1, 'n': null}, '{"f":"[function]","n":null}'),
    ];
    for (final (value, want) in table) {
      expect(encode(value), want, reason: want);
    }
  });

  test('a lone surrogate is escaped', () {
    final lone = String.fromCharCodes([0x78, 0xd800]);
    expect(encode(lone), r'"x\ud800"');
  });

  test('a cycle, and nesting deeper than 10 levels', () {
    final cyclic = <String, Object?>{'name': 'c'};
    cyclic['self'] = cyclic;
    expect(encode(cyclic), '{"name":"c","self":"[cycle]"}');
    final shared = {'n': 1};
    expect(encode([shared, shared]), '[{"n":1},{"n":1}]');

    Object? nest(int levels) {
      Object? v = 'end';
      for (var i = 0; i < levels; i++) {
        v = [v];
      }
      return v;
    }

    expect(encode(nest(10)), '${'[' * 10}"end"${']' * 10}');
    expect(encode(nest(11)), '${'[' * 10}"[deep]"${']' * 10}');
  });

  test('a value that cannot be read is unreadable, and no toString runs', () {
    expect(encode(BadType()), '"[unreadable]"');
    expect(encode(Tricky()), '"[object Tricky]"');
    expect(encode({'k': BadType(), 'ok': 1}), '{"k":"[unreadable]","ok":1}');
  });

  test('the result is valid JSON', () {
    final lone = String.fromCharCodes([0xd800, 0x61]);
    for (final v in [
      'a\u202e\u0000',
      lone,
      {
        'k"\n': [null, 1e21, -5e-7, 0.1],
      },
    ]) {
      expect(() => jsonDecode(encode(v)), returnsNormally);
    }
  });

  test('a list shows its first 100 entries and a count of the rest', () {
    final head = List.generate(100, (i) => i).join(',');
    expect(encode(List.generate(102, (i) => i)), '[$head,"[2 more]"]');
    expect(
      encode(List.generate(100, (_) => 0)),
      '[${List.filled(100, 0).join(',')}]',
    );
  });

  test('a map shows its first 100 keys, and a large value stops at 10000', () {
    final big = {for (var i = 0; i < 102; i++) 'k$i': i};
    final keys = List.generate(100, (i) => '"k$i":$i').join(',');
    expect(encode(big), '{$keys,"[more]":"[2 more]"}');
    // One list shared 100 times on each of 10 levels would be 100^10 entries.
    Object? shared = 1;
    for (var i = 0; i < 10; i++) {
      shared = List.filled(100, shared);
    }
    final out = encode(shared);
    expect(out.length, lessThan(200000));
    expect(out, endsWith(',"[more]","[more]"]'));
    expect(() => jsonDecode(out), returnsNormally);
  });
}
