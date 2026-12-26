import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/draw.dart';
import 'package:lexlegis/src/gen.dart';
import 'package:lexlegis/src/prng.dart';
import 'package:test/test.dart';

Matcher configError(String message) => isA<ConfigurationError>().having(
      (e) => e.message,
      'message',
      'lexlegis: configuration error: $message',
    );

void main() {
  test(
    'Gen.int: a configuration error that names both arguments when min > max',
    () {
      expect(
        () => Gen.int(1, 0),
        throwsA(configError('Gen.int(1, 0) needs min <= max')),
      );
      expect(
        () => Gen.int(200, -10),
        throwsA(configError('Gen.int(200, -10) needs min <= max')),
      );
      expect((Gen.int(5, 5).spec as IntSpec).min, 5);
      final wide =
          Gen.int(-9223372036854775808, 9223372036854775807).spec as IntSpec;
      expect([wide.min, wide.max], [-9223372036854775808, 9223372036854775807]);
    },
  );

  test('Gen.bool and Gen.string describe themselves', () {
    expect(Gen.bool().spec, isA<BoolSpec>());
    expect(Gen.string().spec, isA<StringSpec>());
  });

  test('Gen.choice: a list or a function that returns a list', () {
    expect((Gen.choice([1, 2]).spec as ChoiceSpec).list, [1, 2]);
    List<int> fn() => [];
    final spec = Gen.choice(fn).spec as ChoiceSpec;
    expect(spec.list, isNull);
    expect(spec.fn, same(fn)); // an empty computed list is allowed
  });

  test('Gen.choice: a function whose static type is dynamic is a function', () {
    // The closure returns `dynamic`, so its type is `dynamic Function()`, not `List<Object?> Function()`.
    dynamic d = <int>[10, 20, 30];
    final spec = Gen.choice(() => d).spec as ChoiceSpec;
    expect(spec.list, isNull);
    final list = spec.fn!() as List<Object?>;
    expect(list, [10, 20, 30]);
    final v = [
      for (var i = 0; i < 100; i++) draw(Rng(i), Gen.choice(() => d), list),
    ].cast<int>();
    expect(v.every((x) => x >= 0 && x < 3), isTrue);
    expect(v.toSet().length, 3);
  });

  test(
      'Gen.choice: the result of a function is checked during a run, not at declaration',
      () {
    expect(Gen.choice(() => 5).spec, isA<ChoiceSpec>());
  });

  test('Gen.choice: copies a fixed list', () {
    final list = <Object?>[1, null, 'a'];
    final g = Gen.choice(list);
    list.add(2);
    expect((g.spec as ChoiceSpec).list, [1, null, 'a']);
    expect(() => (g.spec as ChoiceSpec).list!.add(3), throwsUnsupportedError);
  });

  test(
      'Gen.choice: refuses an empty list and a value that is not a list or a function',
      () {
    expect(
      () => Gen.choice([]),
      throwsA(configError('Gen.choice([]) needs at least one value')),
    );
    expect(
      () => Gen.choice({1}),
      throwsA(
        configError(
          'Gen.choice(a ${{
            1
          }.runtimeType}) needs a list or a function that returns a list',
        ),
      ),
    );
    expect(
      () => Gen.choice('ab'),
      throwsA(
        configError(
          'Gen.choice(a String) needs a list or a function that returns a list',
        ),
      ),
    );
    // A function with a required argument cannot be called without one.
    expect(
      () => Gen.choice((int x) => [x]),
      throwsA(isA<ConfigurationError>()),
    );
  });

  test('genText: the text of each generator kind', () {
    expect(genText(Gen.int(-1, 2).spec), 'Gen.int(-1, 2)');
    expect(genText(Gen.bool().spec), 'Gen.bool()');
    expect(genText(Gen.string().spec), 'Gen.string()');
    expect(genText(Gen.choice([1, 2, 3]).spec), 'Gen.choice(3 values)');
    expect(genText(Gen.choice(() => <int>[]).spec), 'Gen.choice(function)');
  });

  test('ConfigurationError is an Error and prints its message', () {
    final e = ConfigurationError('x');
    expect(e, isA<Error>());
    expect(e.toString(), 'lexlegis: configuration error: x');
  });
}
