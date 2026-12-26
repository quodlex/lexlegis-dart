import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/engine.dart';
import 'package:lexlegis/src/types.dart';
import 'package:test/test.dart';

import 'helpers.dart';

Future<Report> search(Law Function() make, {int seed = 1}) =>
    runLaw(make, seed: seed);

/// A wallet with a bug: it lets the balance go below zero.
Law Function() wallet({void Function()? beforeRun, void Function()? afterRun}) {
  var balance = 0;
  return made(
    given: () => balance = 0,
    actions: () => [
      action(
          'deposit',
          {
            'amount': Gen.int(0, 1000),
          },
          (a) => balance += a['amount']! as int),
      action(
          'withdraw',
          {
            'amount': Gen.int(0, 1000),
          },
          (a) => balance -= a['amount']! as int),
    ],
    check: (c) => c.verify(balance >= 0, 'balance is $balance'),
    beforeRun: beforeRun,
    afterRun: afterRun,
  );
}

List<String> view(Report r) => [
      for (final s in r.steps!)
        '${s.action}(${s.input.entries.map((e) => '${e.key}=${e.value}').join(',')})',
    ];

void main() {
  group('shrinking a failure', () {
    test('the wallet shrinks to one withdrawal of 1', () async {
      final r = await search(wallet());
      expect(r.reason, Reason.check);
      expect(r.message, 'balance is -1');
      expect(view(r), ['withdraw(amount=1)']);
      expect(r.seed, 1);
    });

    test('the same seed gives the same report', () async {
      final one = await search(wallet(), seed: 77);
      final two = await search(wallet(), seed: 77);
      expect(view(one), view(two));
      expect([one.message, one.runs], [two.message, two.runs]);
    });

    test('runs counts the search, the repeat and each candidate', () async {
      var before = 0;
      final r = await search(wallet(beforeRun: () => before++));
      expect(r.runs, before);
      expect(r.runs, greaterThan(3));
    });

    test(
      'a failure keeps its reason: an error is not shrunk to a check',
      () async {
        var n = 0;
        final r = await search(
          made(
            given: () => n = 0,
            actions: () => [
              action('add', {'x': Gen.int(0, 100)}, (a) {
                n += a['x']! as int;
                if (n > 5) throw StateError('too big');
              }),
            ],
            check: (c) => c.verify(n >= 0, 'negative'),
          ),
        );
        expect(r.reason, Reason.error);
        expect(r.message, 'action "add": StateError: Bad state: too big');
        expect(r.steps, hasLength(1));
        expect(view(r), ['add(x=6)']);
      },
    );

    test('a failure keeps its error type', () async {
      // Every call fails. A value of 50 or more fails with StateError, a smaller one with ArgumentError.
      final r = await search(
        made(
          actions: () => [
            action('go', {'n': Gen.int(0, 100)}, (a) {
              throw (a['n']! as int) >= 50
                  ? StateError('big')
                  : ArgumentError('small');
            }),
          ],
        ),
      );
      expect(r.reason, Reason.error);
      expect(view(r), hasLength(1));
      final n = r.steps!.single.input['n'];
      if (r.message!.contains('StateError')) {
        expect(n, '50');
      } else {
        expect(r.message, contains('ArgumentError'));
        expect(n, '0');
      }
    });

    test('a vacuous law is not shrunk and has no steps', () async {
      final r = await search(made(actions: () => [go()], check: (_) {}));
      expect(r.reason, Reason.vacuous);
      expect(r.steps, isEmpty);
    });
  });

  group('a failure that does not repeat', () {
    test('the original steps are reported with a note', () async {
      var calls = 0;
      var acted = false;
      final r = await search(
        made(
          given: () {
            calls++;
            acted = false;
          },
          actions: () => [action('go', {}, (_) => acted = true)],
          check: (c) => c.verify(!(calls == 1 && acted), 'first run only'),
        ),
      );
      expect(r.reason, Reason.check);
      expect(
        r.message,
        'first run only; the failure did not repeat, '
        'so these are the original steps',
      );
      expect(r.steps, hasLength(1));
      expect(r.runs, 2);
    });
  });

  group('a hook failure after the failure was found', () {
    test('it stops shrinking and keeps the best failure so far', () async {
      var after = 0;
      final l = wallet(
        afterRun: () {
          if (++after == 4) throw StateError('rollback failed');
        },
      );
      await expectLater(
        search(l),
        throwsA(
          isA<HookError>()
              .having((e) => e.message, 'message', contains('afterRun, run 4'))
              .having((e) => e.found?.reason, 'reason', Reason.check)
              .having((e) => e.found?.runs, 'runs', 4)
              .having((e) => e.found?.steps, 'steps', isNotEmpty),
        ),
      );
      expect(after, 4);
    });
  });

  group('a configuration error after the failure was found', () {
    test('it keeps the failure and names the law', () async {
      var calls = 0;
      var balance = 0;
      final l = made(
        given: () => balance = 0,
        actions: () => [
          action(
              'withdraw',
              {
                'amount': Gen.int(0, ++calls > 3 ? 5 : 1000),
              },
              (a) => balance -= a['amount']! as int),
        ],
        check: (c) => c.verify(balance >= 0, 'balance is $balance'),
      );
      await expectLater(
        search(l),
        throwsA(
          isA<ConfigurationError>().having((e) => e.where, 'where', [
            'law made',
            'actions()'
          ]).having((e) => e.found?.reason, 'reason', Reason.check),
        ),
      );
    });
  });

  test('a passing law with the biggest seed runs all its runs', () async {
    final r = await search(
      made(actions: () => [go()]),
      seed: 9223372036854775807,
    );
    expect(r.passed, isTrue);
    expect(r.runs, 500);
    expect(r.seed, 9223372036854775807);
  });
}

Action go() => action('go', {}, (_) {});
