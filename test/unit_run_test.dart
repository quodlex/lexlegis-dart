import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/draw.dart';
import 'package:lexlegis/src/prng.dart';
import 'package:lexlegis/src/run.dart';
import 'package:lexlegis/src/types.dart';
import 'package:test/test.dart';

import 'helpers.dart';

class Rejected implements Exception {
  @override
  String toString() => '';
}

class _NoText {
  @override
  String toString() => throw StateError('no');
}

Action go() => action('go', {}, (_) {});

Choose random() => randomChooser(Rng(1));

Matcher step(String name, Map<String, String> input, bool rejected) =>
    isA<ReportStep>()
        .having((s) => s.action, 'action', name)
        .having((s) => s.input, 'input', input)
        .having((s) => s.rejected, 'rejected', rejected);

Matcher failure(Reason reason, String message, [String? errType]) =>
    isA<Failure>()
        .having((f) => f.reason, 'reason', reason)
        .having((f) => f.message, 'message', message)
        .having((f) => f.errType, 'errType', errType);

TypeMatcher<HookError> hookError(String message) =>
    isA<HookError>().having((e) => e.message, 'message', message);

Future<Failure?> failureOf(Law Function() make) async =>
    (await runOnce(newCtx(make), random())).failure;

void main() {
  test(
    'a passing run records its steps, accepted calls are not rejected',
    () async {
      final ctx = newCtx(
        made(
          actions: () => [
            action('inc', {'n': Gen.int(1, 1)}, (_) {}),
          ],
          maxActions: 3,
        ),
      );
      final out = await runOnce(ctx, random());
      expect(out.failure, isNull);
      expect(out.steps, everyElement(step('inc', {'n': '1'}, false)));
      expect(out.steps.length, 3);
      expect(out.taken.length, 3);
      expect(ctx.count, 1);
      expect(ctx.tally.verified, 4);
    },
  );

  test(
    'the tally keeps counting across runs and keeps the action names',
    () async {
      final ctx = newCtx(made(actions: () => [go()], maxActions: 3));
      await runOnce(ctx, random());
      var t = ctx.tally.actions.single;
      expect([t.name, t.available, t.selected, t.accepted], ['go', 3, 3, 3]);
      await runOnce(ctx, random());
      t = ctx.tally.actions.single;
      expect([t.available, t.selected, t.accepted], [6, 6, 6]);
      expect(ctx.count, 2);
    },
  );

  test(
    'a run takes exactly maxActions steps and stops when none is available',
    () async {
      final two = await runOnce(
        newCtx(made(actions: () => [go()], maxActions: 2)),
        random(),
      );
      expect(two.steps.length, 2);
      final none = await runOnce(
        newCtx(made(actions: () => [go().when(() => false)])),
        random(),
      );
      expect(none.steps, isEmpty);
      expect(none.failure, isNull);
      var n = 0;
      final stops = await runOnce(
        newCtx(made(actions: () => [go().when(() => n++ < 2)], maxActions: 10)),
        random(),
      );
      expect(stops.steps.length, 2);
    },
  );

  test('an empty computed list makes an action unavailable', () async {
    final seen = <Object?>[];
    final out = await runOnce(
      newCtx(
        made(
          actions: () => [
            action(
                'pick',
                {
                  'c': Gen.choice(['p', 'q']),
                },
                (a) => seen.add(a['c'])),
          ],
        ),
      ),
      random(),
    );
    expect(out.steps.length, 20);
    expect(seen, everyElement(anyOf('p', 'q')));
    final empty = await runOnce(
      newCtx(
        made(
          actions: () => [
            action('pick', {'c': Gen.choice(() => <String>[])}, (_) {}),
          ],
        ),
      ),
      random(),
    );
    expect(empty.steps, isEmpty);
  });

  test(
    'a computed list is read for each step, and an entry is a value',
    () async {
      final list = <int>[];
      final out = await runOnce(
        newCtx(
          made(
            actions: () => [
              action(
                  'add',
                  {
                    'v': Gen.choice(() => [...list, 10]),
                  },
                  (a) => list.add(a['v']! as int)),
            ],
            maxActions: 3,
          ),
        ),
        random(),
      );
      expect(out.steps.length, 3);
      expect(out.steps.first.input, {'v': '10'});
    },
  );

  test(
      'a computed list from a dynamic function gives a value, and a result that is not a list is refused',
      () async {
    dynamic d = <int>[7];
    final seen = <Object?>[];
    final out = await runOnce(
      newCtx(made(
          actions: () => [
                action('pick', {'v': Gen.choice(() => d)},
                    (a) => seen.add(a['v'])),
              ],
          maxActions: 3)),
      random(),
    );
    expect(out.failure, isNull);
    expect(seen, [7, 7, 7]);
    await expectLater(
      runOnce(
        newCtx(made(
            actions: () => [
                  action('pick', {'v': Gen.choice(() => 5)}, (_) {}),
                ])),
        random(),
      ),
      throwsA(isA<ConfigurationError>().having(
          (e) => e.what, 'what', contains('the computed list returned 5'))),
    );
  });

  test('replaying no steps ends the run', () async {
    final out = await runOnce(
      newCtx(made(actions: () => [go()])),
      replayChooser([]),
    );
    expect(out.steps, isEmpty);
    expect(out.failure, isNull);
  });

  test(
    'replaying steps gives the same inputs, and skips an unavailable step',
    () async {
      List<Action> two() => [
            action('a', {'n': Gen.int(0, 1000), 's': Gen.string()}, (_) {}),
            action('b', {'c': Gen.bool()}, (_) {}),
          ];
      final first = await runOnce(newCtx(made(actions: two)), random());
      final again = await runOnce(
        newCtx(made(actions: two)),
        replayChooser(first.taken),
      );
      expect(
        [for (final s in again.steps) "${s.action} ${s.input}"],
        [for (final s in first.steps) "${s.action} ${s.input}"],
      );
      // Action b is never available, so its recorded steps are skipped.
      final only = await runOnce(
        newCtx(made(actions: () => [two()[0], two()[1].when(() => false)])),
        replayChooser(first.taken),
      );
      expect(only.steps.map((s) => s.action).toSet(), {'a'});
      expect(only.steps.length, first.taken.where((r) => r.a == 0).length);
    },
  );

  test('failure messages say where the error came from', () async {
    expect(
      await failureOf(
        made(given: () => throw StateError('g'), actions: () => [go()]),
      ),
      failure(Reason.error, 'setup: StateError: Bad state: g', 'StateError'),
    );
    expect(
      await failureOf(made(actions: () => throw ArgumentError('a'))),
      failure(
        Reason.error,
        'actions: ArgumentError: Invalid argument(s): a',
        'ArgumentError',
      ),
    );
    expect(
      await failureOf(
        made(check: (_) => throw StateError('c'), actions: () => [go()]),
      ),
      failure(Reason.error, 'check: StateError: Bad state: c', 'StateError'),
    );
    expect(
      await failureOf(
        made(
          actions: () => [
            action('explode', {}, (_) => throw StateError('boom')),
          ],
        ),
      ),
      failure(
        Reason.error,
        'action "explode": StateError: Bad state: boom',
        'StateError',
      ),
    );
    var n = 0;
    expect(
      await failureOf(
        made(
          actions: () => [
            go().when(() {
              if (n++ > 0) throw StateError('w');
              return true;
            }),
          ],
        ),
      ),
      failure(
        Reason.error,
        'condition "go": StateError: Bad state: w',
        'StateError',
      ),
    );
    expect(
      await failureOf(
        made(
          actions: () => [
            action(
                'choose',
                {
                  'c': Gen.choice(() => throw StateError('l')),
                },
                (_) {}),
          ],
        ),
      ),
      failure(
        Reason.error,
        'choice "choose": StateError: Bad state: l',
        'StateError',
      ),
    );
  });

  test('a value that is not an Error or Exception can be thrown', () async {
    expect(
      await failureOf(made(given: () => throw 'text', actions: () => [go()])),
      failure(Reason.error, 'setup: String: text', 'String'),
    );
  });

  test('an async setup, action and check are awaited', () async {
    final calls = <String>[];
    final out = await runOnce(
      newCtx(
        made(
          given: () async {
            await Future<void>.delayed(Duration.zero);
            calls.add('given');
          },
          actions: () => [
            action('a', {}, (_) async {
              await Future<void>.delayed(Duration.zero);
              calls.add('a');
            }),
          ],
          check: (c) async {
            await Future<void>.delayed(Duration.zero);
            calls.add('check');
            c.verify(true, '');
          },
          maxActions: 1,
        ),
      ),
      random(),
    );
    expect(out.failure, isNull);
    expect(calls, ['given', 'check', 'a', 'check']);
  });

  test('a failed check has no error type, and ends the run at once', () async {
    final bad = made(
      actions: () => [go()],
      check: (c) => c.verify(false, 'broken'),
    );
    final out = await runOnce(newCtx(bad), random());
    expect(out.failure, failure(Reason.check, 'broken'));
    expect(out.steps, isEmpty);

    var n = 0;
    final later = made(
      actions: () => [go()],
      check: (c) => c.verify(n++ < 1, 'later'),
    );
    final out2 = await runOnce(newCtx(later), random());
    expect(out2.steps.length, 1);
    expect(out2.failure, failure(Reason.check, 'later'));
  });

  test(
    'the first failed message is kept, and an empty one is check failed',
    () async {
      expect(
        await failureOf(
          made(
            actions: () => [go()],
            check: (c) {
              c.verify(false, 'first');
              c.verify(false, 'second');
            },
          ),
        ),
        failure(Reason.check, 'first'),
      );
      expect(
        await failureOf(
          made(actions: () => [go()], check: (c) => c.verify(false, '')),
        ),
        failure(Reason.check, 'check failed'),
      );
    },
  );

  test(
    'an AssertionError and a TestFailure are failed verifications',
    () async {
      expect(
        await failureOf(
          made(
            actions: () => [go()],
            check: (c) => throw AssertionError('balance is -1'),
          ),
        ),
        failure(Reason.check, 'balance is -1'),
      );
      expect(
        await failureOf(
          made(actions: () => [go()], check: (c) => throw AssertionError()),
        ),
        failure(Reason.check, 'check failed'),
      );
      expect(
        await failureOf(
          made(
            actions: () => [go()],
            check: (c) => throw TestFailure('x was 3'),
          ),
        ),
        failure(Reason.check, 'x was 3'),
      );
    },
  );

  test('another throw is an error, even after a failed verification', () async {
    expect(
      await failureOf(
        made(
          actions: () => [go()],
          check: (c) {
            c.verify(false, 'first');
            throw StateError('later');
          },
        ),
      ),
      failure(
        Reason.error,
        'check: StateError: Bad state: later',
        'StateError',
      ),
    );
  });

  test('a verification after the check settled is not counted', () async {
    late C kept;
    final ctx = newCtx(
      made(
        actions: () => [go()],
        check: (c) {
          kept = c;
        },
      ),
    );
    await runOnce(ctx, random());
    kept.verify(true, 'late');
    expect(kept.count, 0);
    expect(ctx.tally.verified, 0);
  });

  test('a rejection is recorded and the run goes on', () async {
    final ctx = newCtx(
      made(
        actions: () => [action('r', {}, (_) => throw Rejected())],
        rejections: [reject<Rejected>()],
        maxActions: 4,
      ),
    );
    final out = await runOnce(ctx, random());
    expect(out.failure, isNull);
    expect(out.steps, everyElement(step('r', {}, true)));
    expect(out.steps.length, 4);
    final t = ctx.tally.actions.single;
    expect(
      [t.available, t.selected, t.accepted, t.rejection],
      [4, 4, 0, 'Rejected: '],
    );
  });

  test(
    'an error that is not a rejection fails the run with its steps',
    () async {
      final out = await runOnce(
        newCtx(
          made(
            actions: () => [
              action('explode', {}, (_) => throw StateError('x')),
            ],
            rejections: [reject<Rejected>()],
          ),
        ),
        random(),
      );
      expect(out.failure?.reason, Reason.error);
      expect(out.steps.length, 1);
      expect(out.steps.single.rejected, isFalse);
    },
  );

  test('a throwing rejection test is an error of the action', () async {
    expect(
      await failureOf(
        made(
          actions: () => [action('r', {}, (_) => throw Rejected())],
          rejections: [(_) => throw StateError('p')],
        ),
      ),
      failure(
        Reason.error,
        'action "r": StateError: Bad state: p',
        'StateError',
      ),
    );
  });

  test('a ConfigurationError is never a rejection', () async {
    final ctx = newCtx(
      made(
        actions: () => [
          action('c', {}, (_) => throw ConfigurationError('mine')),
        ],
        rejections: [(_) => true],
      ),
    );
    await expectLater(
      runOnce(ctx, random()),
      throwsA(isA<ConfigurationError>()),
    );
  });

  test('the declarations must not change between runs', () async {
    var max = 0;
    final ctx = newCtx(
      made(
        actions: () => [
          action('a', {'x': Gen.int(0, max++)}, (_) {}),
        ],
      ),
    );
    await runOnce(ctx, random());
    await expectLater(
      runOnce(ctx, random()),
      throwsA(
        isA<ConfigurationError>()
            .having((e) => e.where, 'where', ['actions()']).having(
          (e) => e.what,
          'what',
          startsWith('action a was a(x: Gen.int(0, 0))'),
        ),
      ),
    );
  });

  test(
    'a configuration error from the law is not turned into a failure',
    () async {
      await expectLater(
        runOnce(newCtx(made(actions: () => [])), random()),
        throwsA(
          isA<ConfigurationError>().having(
            (e) => e.message,
            'message',
            'lexlegis: configuration error: actions(): it returned no action. A law needs at least one action',
          ),
        ),
      );
      await expectLater(
        runOnce(
          newCtx(
            made(
              actions: () => [go()],
              given: () => throw ConfigurationError('own', ['mine']),
            ),
          ),
          random(),
        ),
        throwsA(
          isA<ConfigurationError>().having((e) => e.where, 'where', ['mine']),
        ),
      );
    },
  );

  test('a configuration error with no place gets the source', () async {
    await expectLater(
      runOnce(
        newCtx(
          made(
            actions: () => [go()],
            given: () => throw ConfigurationError('own'),
          ),
        ),
        random(),
      ),
      throwsA(
        isA<ConfigurationError>().having((e) => e.where, 'where', ['setup']),
      ),
    );
  });

  group('hooks', () {
    test(
      'beforeRun fails: afterRun still runs and the body does not',
      () async {
        final calls = <String>[];
        final l = made(
          given: () => calls.add('given'),
          actions: () => [go()],
          beforeRun: () => throw StateError('b'),
          afterRun: () => calls.add('after'),
        );
        await expectLater(
          runOnce(newCtx(l), random()),
          throwsA(
            hookError(
              'lexlegis: hook failure: law made, beforeRun, run 1: StateError: Bad state: b',
            ),
          ),
        );
        expect(calls, ['after']);
      },
    );

    test('afterRun fails', () async {
      final l = made(
        actions: () => [go()],
        afterRun: () => throw StateError('a'),
      );
      await expectLater(
        runOnce(newCtx(l), random()),
        throwsA(
          hookError(
            'lexlegis: hook failure: law made, afterRun, run 1: StateError: Bad state: a',
          ),
        ),
      );
    });

    test(
      'both fail: two lines, beforeRun first, the cause is the first',
      () async {
        final first = StateError('b');
        final l = made(
          actions: () => [go()],
          beforeRun: () => throw first,
          afterRun: () => throw StateError('a'),
        );
        await expectLater(
          runOnce(newCtx(l), random()),
          throwsA(
            hookError(
              'lexlegis: hook failure: law made, beforeRun, run 1: StateError: Bad state: b\n'
              'lexlegis: hook failure: law made, afterRun, run 1: StateError: Bad state: a',
            ).having((e) => e.cause, 'cause', same(first)),
          ),
        );
      },
    );

    test(
      'a hook failure keeps a configuration error of the same run',
      () async {
        final l = made(
          actions: () => [],
          afterRun: () => throw StateError('a'),
        );
        await expectLater(
          runOnce(newCtx(l), random()),
          throwsA(
            hookError(
              'lexlegis: hook failure: law made, afterRun, run 1: StateError: Bad state: a\n'
              'lexlegis: configuration error: law made, actions(): it returned no action. A law needs at least one action',
            ),
          ),
        );
      },
    );

    test('a hook failure carries the outcome of a body that ran', () async {
      final l = made(
        actions: () => [go()],
        check: (c) => c.verify(false, 'bad'),
        afterRun: () => throw StateError('a'),
      );
      await expectLater(
        runOnce(newCtx(l), random()),
        throwsA(
          isA<HookError>().having(
            (e) => e.run?.failure?.message,
            'run failure',
            'bad',
          ),
        ),
      );
    });

    test('a value that cannot become text is described without it', () async {
      final l = made(actions: () => [go()], beforeRun: () => throw _NoText());
      await expectLater(
        runOnce(newCtx(l), random()),
        throwsA(
          hookError(
            'lexlegis: hook failure: law made, beforeRun, run 1: _NoText: the value could not be converted to text',
          ),
        ),
      );
    });

    test('an async hook failure is awaited', () async {
      final l = made(
        actions: () => [go()],
        beforeRun: () async {
          await Future<void>.delayed(Duration.zero);
          throw StateError('b');
        },
      );
      await expectLater(
        runOnce(newCtx(l), random()),
        throwsA(isA<HookError>()),
      );
    });

    test('the hooks run in order around the body, once per run', () async {
      final calls = <String>[];
      final l = made(
        given: () => calls.add('given'),
        actions: () => [action('a', {}, (_) => calls.add('a'))],
        check: (c) {
          calls.add('check');
          c.verify(true, '');
        },
        maxActions: 1,
        beforeRun: () => calls.add('before'),
        afterRun: () => calls.add('after'),
      );
      await runOnce(newCtx(l), random());
      expect(calls, ['before', 'given', 'check', 'a', 'check', 'after']);
    });

    test('afterRun runs when the run fails', () async {
      var after = 0;
      final l = made(
        actions: () => [action('x', {}, (_) => throw StateError('e'))],
        afterRun: () => after++,
      );
      await runOnce(newCtx(l), random());
      expect(after, 1);
    });
  });
}
