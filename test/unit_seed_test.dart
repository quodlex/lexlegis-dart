import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/seed.dart';
import 'package:test/test.dart';

const maxSeed = 9223372036854775807;

void main() {
  group('parseSeed', () {
    test('digits from 0 to 2^63-1, leading zeros are valid', () {
      expect(parseSeed('0'), 0);
      expect(parseSeed('9223372036854775807'), maxSeed);
      expect(parseSeed('007'), 7);
      expect(parseSeed('${'0' * 40}12'), 12);
    });

    test('anything else is a configuration error with the TypeScript text', () {
      const bad = [
        '',
        '-1',
        '+5',
        '-0',
        '1.5',
        '1e3',
        '0x10',
        '1_000',
        ' 5',
        '5 ',
        '5\n',
        '\u0665',
        '9223372036854775808',
        '99999999999999999999999',
        '12abc',
        'abc12',
      ];
      for (final value in bad) {
        expect(
          () => parseSeed(value),
          throwsA(
            isA<ConfigurationError>().having(
              (e) => e.message,
              'message',
              'lexlegis: configuration error: LEXLEGIS_SEED is ${_json(value)}, '
                  'want ASCII digits only, a whole number from 0 to 9223372036854775807',
            ),
          ),
          reason: value,
        );
      }
    });
  });

  group('readSeed', () {
    test(
      'the variable when it is set, also when empty, else a fresh value',
      () {
        expect(readSeed({}, () => -1), maxSeed);
        expect(readSeed({}, () => 5), 5);
        expect(readSeed({'LEXLEGIS_SEED': '42'}, () => 1), 42);
        expect(
          () => readSeed({'LEXLEGIS_SEED': ''}, () => 1),
          throwsA(isA<ConfigurationError>()),
        );
      },
    );

    test('a fresh seed is a 63-bit value that is not always the same', () {
      final seeds = {for (var i = 0; i < 20; i++) readSeed({})};
      expect(seeds.every((s) => s >= 0), isTrue);
      expect(seeds.length, greaterThan(1));
    });
  });
}

String _json(String s) => const {'': '""', '5\n': r'"5\n"'}[s] ?? '"$s"';
