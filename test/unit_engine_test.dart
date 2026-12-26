import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/engine.dart';
import 'package:lexlegis/src/types.dart';
import 'package:test/test.dart';

import 'helpers.dart';

class Rejected implements Exception {
  @override
  String toString() => '';
}

Action go() => action('go', {}, (_) {});

Future<Report> search(Law Function() make, {int seed = 1, Law? first}) =>
    runLaw(make, seed: seed, first: first);

Matcher vacuousWith(List<String> lines) => isA<Report>()
    .having((r) => r.reason, 'reason', Reason.vacuous)
    .having((r) => r.steps, 'steps', isEmpty)
    .having(
      (r) => r.message,
      'message',
      [
        'no failure was found, but the search tested too little:',
        ...lines,
      ].join('\n'),
    );

void main() {
  group('a passing law', () {
    test('runs every run and passes', () async {
      var runsSeen = 0;
      final r = await search(
        made(actions: () => [go()], runs: 40, beforeRun: () => runsSeen++),
      );
      expect(r.passed, isTrue);
      expect(r.name, 'made');
      expect(r.seed, 1);
      expect(r.runs, 40);
      expect(r.reason, isNull);
      expect(r.message, isNull);
      expect(r.steps, isNull);
      expect(
        runsSeen,
        40,
      ); // the factory call that reads the limits is not a run
    });

    test('the default is 500 runs of at most 20 actions', () async {
      var steps = 0;
      final r = await search(
        made(actions: () => [action('a', {}, (_) => steps++)]),
      );
      expect(r.runs, 500);
      expect(steps, 500 * 20);
    });

    test('the same seed gives the same steps', () async {
      Law Function() make(List<String> log) => made(
            actions: () => [
              action(
                  'a', {'n': Gen.int(0, 1000)}, (a) => log.add('a${a['n']}')),
              action('b', {'s': Gen.string()}, (a) => log.add('b${a['s']}')),
            ],
            runs: 30,
          );
      final one = <String>[];
      final two = <String>[];
      final three = <String>[];
      await search(make(one), seed: 5);
      await search(make(two), seed: 5);
      await search(make(three), seed: 6);
      expect(one, two);
      expect(one, isNot(three));
    });

    test('a late verification is enough', () async {
      var counter = 0;
      final r = await search(
        made(
          given: () => counter = 0,
          actions: () => [action('add', {}, (_) => counter++)],
          check: (c) {
            if (counter > 0) c.verify(true, '');
          },
        ),
      );
      expect(r.passed, isTrue);
    });

    test('a condition lets two actions pass', () async {
      var open = false;
      final r = await search(
        made(
          given: () => open = false,
          actions: () => [
            action('open', {}, (_) {
              if (open) throw StateError('open');
              open = true;
            }).when(() => !open),
            action('close', {}, (_) {
              if (!open) throw StateError('close');
              open = false;
            }).when(() => open),
          ],
        ),
      );
      expect(r.passed, isTrue);
    });

    test('a run ends early when no action is available', () async {
      var n = 0;
      var total = 0;
      final r = await search(
        made(
          given: () => n = 0,
          actions: () => [
            action('a', {}, (_) {
              n++;
              total++;
            }).when(() => n < 2),
          ],
        ),
      );
      expect(r.passed, isTrue);
      expect(total, 2 * 500);
    });
  });

  group('a failing law', () {
    test('the first failing run stops the search with its steps', () async {
      var balance = 0;
      final r = await search(
        made(
          given: () => balance = 0,
          actions: () => [
            action(
                'withdraw',
                {
                  'amount': Gen.int(0, 5),
                },
                (a) => balance -= a['amount']! as int),
          ],
          check: (c) => c.verify(balance >= 0, 'balance is $balance'),
        ),
      );
      expect(r.passed, isFalse);
      expect(r.reason, Reason.check);
      expect(r.message, startsWith('balance is -'));
      expect(r.seed, 1);
      expect(r.runs, lessThan(500));
      expect(r.steps!.last.action, 'withdraw');
      expect(r.steps!.last.rejected, isFalse);
      expect(r.steps!.last.input.keys, ['amount']);
    });

    test('an error fails the law with the error type', () async {
      final r = await search(
        made(
          actions: () => [action('explode', {}, (_) => throw StateError('x'))],
        ),
      );
      expect(r.reason, Reason.error);
      expect(r.message, 'action "explode": StateError: Bad state: x');
      expect(r.steps!.map((s) => s.action), ['explode']);
      // The search, the repeat and one candidate.
      expect(r.runs, 3);
    });

    test('a setup error fails the law with no steps', () async {
      final r = await search(
        made(given: () => throw StateError('g'), actions: () => [go()]),
      );
      expect(r.reason, Reason.error);
      expect(r.message, 'setup: StateError: Bad state: g');
      expect(r.steps, isEmpty);
    });

    test('a check after a rejection fails', () async {
      var flag = false;
      final r = await search(
        made(
          given: () => flag = false,
          actions: () => [
            action('break', {}, (_) {
              flag = true;
              throw Rejected();
            }),
          ],
          rejections: [reject<Rejected>()],
          check: (c) => c.verify(!flag, 'flag is set'),
        ),
      );
      expect(r.reason, Reason.check);
      expect(r.message, 'flag is set');
      expect(r.steps!.single.action, 'break');
      expect(r.steps!.single.rejected, isTrue);
    });

    test('a subclass of a rejection is a rejection', () async {
      final r = await search(
        made(
          actions: () => [action('r', {}, (_) => throw _Sub())],
          rejections: [reject<Rejected>()],
          check: (c) => c.verify(true, ''),
        ),
      );
      // Every call is rejected, so the law is vacuous and not an error.
      expect(r.reason, Reason.vacuous);
    });
  });

  group('vacuity', () {
    test('an action that is always rejected', () async {
      final r = await search(
        made(
          actions: () => [
            action('open', {}, (_) {}),
            action('close', {}, (_) => throw Rejected()),
          ],
          rejections: [reject<Rejected>()],
        ),
      );
      expect(
        r,
        vacuousWith([
          'action close: always rejected (Rejected: ). Check its inputs, its condition and rejections().',
        ]),
      );
    });

    test('no verification', () async {
      final r = await search(made(actions: () => [go()], check: (_) {}));
      expect(
        r,
        vacuousWith([
          'no check verified anything in any run. Call c.verify in check. A passing expect is not a verification.',
        ]),
      );
    });

    test('a passing expect is not a verification', () async {
      final r = await search(
        made(actions: () => [go()], check: (_) => expect(1, 1)),
      );
      expect(r.reason, Reason.vacuous);
      expect(r.message, contains('A passing expect is not a verification.'));
    });

    test('an action that is never available', () async {
      final r = await search(
        made(
          actions: () => [go(), action('never', {}, (_) {}).when(() => false)],
        ),
      );
      expect(
        r,
        vacuousWith([
          'action never: never available. Check its condition and its choice functions.',
        ]),
      );
    });

    test('an action that is never selected', () async {
      final r = await search(
        made(
          actions: () => [go(), action('rare', {}, (_) {})],
          runs: 1,
          maxActions: 1,
        ),
      );
      // With one run of one step, one of the two actions is not selected.
      expect(r.reason, Reason.vacuous);
      expect(
        r.message,
        matches(
          RegExp(
            r'action (go|rare): never selected\. Raise runs\(\) or maxActions\(\)\.',
          ),
        ),
      );
    });

    test('all the reasons are listed together, in action order', () async {
      final r = await search(
        made(
          actions: () => [
            action('a', {}, (_) => throw Rejected()),
            action('b', {}, (_) {}).when(() => false),
          ],
          rejections: [reject<Rejected>()],
          check: (_) {},
        ),
      );
      expect(r.message!.split('\n'), [
        'no failure was found, but the search tested too little:',
        'action a: always rejected (Rejected: ). Check its inputs, its condition and rejections().',
        'action b: never available. Check its condition and its choice functions.',
        'no check verified anything in any run. Call c.verify in check. A passing expect is not a verification.',
      ]);
      expect(r.steps, isEmpty);
    });

    test('a failure is reported instead of vacuity', () async {
      final r = await search(
        made(
          actions: () => [action('x', {}, (_) => throw StateError('e'))],
          check: (_) {},
        ),
      );
      expect(r.reason, Reason.error);
    });

    test('a run that verifies nothing is allowed', () async {
      var n = 0;
      final r = await search(
        made(
          actions: () => [action('a', {}, (_) => n++)],
          given: () => n = 0,
          check: (c) {
            if (n > 1) c.verify(true, '');
          },
        ),
      );
      expect(r.passed, isTrue);
    });
  });

  group('configuration', () {
    test('a factory that gives the same object twice', () async {
      final one = MadeLaw(onActions: () => [go()]);
      await expectLater(
        search(() => one),
        throwsA(
          isA<ConfigurationError>().having(
            (e) => e.message,
            'message',
            contains('the factory returned the same object twice'),
          ),
        ),
      );
    });

    test('a limit below 1', () async {
      await expectLater(
        search(made(actions: () => [go()], runs: 0)),
        throwsA(
          isA<ConfigurationError>().having(
            (e) => e.message,
            'message',
            'lexlegis: configuration error: law made, runs(): it must return a whole number of 1 or more, got 0',
          ),
        ),
      );
      await expectLater(
        search(made(actions: () => [go()], maxActions: 0)),
        throwsA(isA<ConfigurationError>()),
      );
    });

    test('no action', () async {
      await expectLater(
        search(made(actions: () => [])),
        throwsA(isA<ConfigurationError>()),
      );
    });

    test('a changed declaration', () async {
      var max = 0;
      await expectLater(
        search(
          made(
            actions: () => [
              action('a', {'x': Gen.int(0, max++)}, (_) {}),
            ],
          ),
        ),
        throwsA(
          isA<ConfigurationError>().having(
              (e) => e.where, 'where', ['law made', 'actions()']).having(
            (e) => e.message,
            'message',
            contains('action a was a(x: Gen.int(0, 0))'),
          ),
        ),
      );
    });

    test('a configuration error names the law', () async {
      await expectLater(
        search(
          made(
            actions: () => [go()],
            given: () => throw ConfigurationError('own'),
          ),
        ),
        throwsA(
          isA<ConfigurationError>().having(
            (e) => e.message,
            'message',
            'lexlegis: configuration error: law made, setup: own',
          ),
        ),
      );
    });
  });

  group('hooks', () {
    test('both hooks run for every run', () async {
      var before = 0;
      var after = 0;
      final r = await search(
        made(
          actions: () => [go()],
          runs: 25,
          beforeRun: () => before++,
          afterRun: () => after++,
        ),
      );
      expect(r.runs, 25);
      expect([before, after], [25, 25]);
    });

    test('afterRun runs for a failing run', () async {
      var before = 0;
      var after = 0;
      final r = await search(
        made(
          actions: () => [action('x', {}, (_) => throw StateError('e'))],
          beforeRun: () => before++,
          afterRun: () => after++,
        ),
      );
      expect(before, r.runs);
      expect(after, r.runs);
    });

    test('a hook failure stops the search with a HookError', () async {
      var runs = 0;
      final l = made(
        actions: () => [go()],
        beforeRun: () {
          if (++runs == 4) throw StateError('db is down');
        },
      );
      await expectLater(
        search(l),
        throwsA(
          isA<HookError>()
              .having(
                (e) => e.message,
                'message',
                'lexlegis: hook failure: law made, beforeRun, run 4: StateError: Bad state: db is down',
              )
              .having((e) => e.found, 'found', isNull),
        ),
      );
      expect(runs, 4);
    });

    test('a hook failure keeps the failure of the same run', () async {
      var balance = 0;
      final l = made(
        given: () => balance = 0,
        actions: () => [action('take', {}, (_) => balance--)],
        check: (c) => c.verify(balance >= 0, 'balance is $balance'),
        afterRun: () => throw StateError('rollback failed'),
      );
      await expectLater(
        search(l, seed: 9),
        throwsA(
          isA<HookError>().having((e) => e.found, 'found', isNotNull).having(
            (e) => [
              e.found!.reason,
              e.found!.message,
              e.found!.seed,
              e.found!.runs,
              e.found!.steps!.length,
            ],
            'found',
            [Reason.check, 'balance is -1', 9, 1, 1],
          ),
        ),
      );
    });

    test('the hook error says that the law did not run', () async {
      final l = made(actions: () => [go()], afterRun: () => throw 'oops');
      await expectLater(
        search(l),
        throwsA(
          isA<HookError>().having(
            (e) => e.toString(),
            'text',
            'lexlegis: hook failure: law made, afterRun, run 1: String: oops',
          ),
        ),
      );
    });
  });
}

class _Sub extends Rejected {}
