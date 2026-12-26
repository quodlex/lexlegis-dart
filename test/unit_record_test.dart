import 'dart:convert';

import 'package:lexlegis/src/record.dart';
import 'package:test/test.dart';

String text(Map<String, Object?> m) => jsonEncode(m);

Matcher bad(String part) => throwsA(
      isA<FormatException>()
          .having((e) => e.message, 'message', contains(part)),
    );

void main() {
  test('a failed record keeps every field through a round trip', () {
    final r = LawRecord(
      'wallet',
      'failed',
      seed: '9223372036854775807',
      reason: 'check',
      message: 'balance is -1',
      runs: 17,
      steps: [
        RecordStep('withdraw', {'amount': '101'}, false),
        RecordStep('open', {}, true),
      ],
    );
    final back = parseRecord(jsonEncode(r.toJson()));
    expect(jsonEncode(back.toJson()), jsonEncode(r.toJson()));
    expect(back.steps!.last.rejected, isTrue);
    expect(back.seed, '9223372036854775807');
  });

  test('a registered or filtered record needs only a name and a state', () {
    for (final s in ['registered', 'filtered', 'started']) {
      expect(parseRecord(text({'law': 'a', 'state': s})).state, s);
    }
  });

  test('a record that is not valid is refused with a reason', () {
    expect(() => parseRecord('[]'), bad('no object'));
    expect(() => parseRecord('{'), throwsFormatException);
    expect(() => parseRecord(text({'law': 1, 'state': 'passed'})),
        bad('law name'));
    expect(() => parseRecord(text({'law': 'a', 'state': 'weird'})),
        bad('unknown state'));
    expect(
      () => parseRecord(
          text({'law': 'a', 'state': 'passed', 'seed': 'x', 'runs': 1})),
      bad('seed'),
    );
    expect(
      () => parseRecord(
          text({'law': 'a', 'state': 'passed', 'seed': '1', 'runs': -1})),
      bad('runs'),
    );
    expect(() => parseRecord(text({'law': 'a', 'state': 'passed'})),
        bad('passed law'));
    expect(() => parseRecord(text({'law': 'a', 'state': 'did not run'})),
        bad('cause'));
    expect(
      () => parseRecord(text({
        'law': 'a',
        'state': 'failed',
        'seed': '1',
        'runs': 1,
        'reason': 'check',
        'message': 'm',
        'steps': [
          {
            'action': 'x',
            'input': {'k': 'not json'},
            'rejected': false
          },
        ],
      })),
      bad('steps'),
    );
  });

  test('a did not run record may keep the failure found before the stop', () {
    final r = parseRecord(text({
      'law': 'a',
      'state': 'did not run',
      'cause': 'hook',
      'seed': '3',
      'runs': 2,
      'reason': 'error',
      'message': 'm',
      'steps': <Object?>[],
    }));
    expect(r.reason, 'error');
    expect(
      () => parseRecord(text({
        'law': 'a',
        'state': 'did not run',
        'cause': 'hook',
        'reason': 'error',
      })),
      bad('kept failure'),
    );
  });
}
