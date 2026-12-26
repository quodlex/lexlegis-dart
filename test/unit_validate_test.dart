import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/validate.dart';
import 'package:test/test.dart';

const prefix = 'lexlegis: configuration error: ';

Matcher refuses(String message) => isA<ConfigurationError>().having(
      (e) => e.message,
      'message',
      prefix + message,
    );

class OkLaw extends Law {
  const OkLaw();
  @override
  void given() {}
  @override
  List<Action> actions() => [action('go', {}, (_) {})];
  @override
  void check(C c) {}
}

class OtherLaw extends OkLaw {}

class LimitLaw extends OkLaw {
  LimitLaw({this.runsValue = 500, this.maxValue = 20, this.fn});
  final int runsValue;
  final int maxValue;
  final List<Rejection> Function()? fn;
  @override
  int runs() => runsValue;
  @override
  int maxActions() => maxValue;
  @override
  List<Rejection> rejections() => fn == null ? const [] : fn!();
}

class ActionsLaw extends OkLaw {
  ActionsLaw(this.fn);
  final List<Action> Function() fn;
  @override
  List<Action> actions() => fn();
}

class Rejected implements Exception {}

Action a(String name, Map<String, InputGen> inputs) =>
    action(name, inputs, (_) {});

void main() {
  group('the factory result', () {
    test('a new object of the same class each time', () {
      final seen = Set<Law>.identity();
      final first = checkFactoryResult(OkLaw(), null, seen);
      expect(checkFactoryResult(OkLaw(), first, seen), isA<OkLaw>());
      expect(seen.length, 2);
    });

    test('another class than at registration is an error', () {
      final seen = Set<Law>.identity();
      final first = checkFactoryResult(OkLaw(), null, seen);
      expect(
        () => checkFactoryResult(OtherLaw(), first, seen),
        throwsA(
          refuses(
            'factory: the factory returned an object of class OtherLaw, but of class OkLaw at registration. It must always return the same class',
          ),
        ),
      );
    });

    test('the same object twice is an error, also a const object', () {
      final seen = Set<Law>.identity();
      final first = checkFactoryResult(OkLaw(), null, seen);
      const why =
          'factory: the factory returned the same object twice. It must return a new object on each call';
      expect(
        () => checkFactoryResult(first, first, seen),
        throwsA(refuses(why)),
      );
      const c = _ConstLaw();
      final s2 = Set<Law>.identity();
      final f2 = checkFactoryResult(c, null, s2);
      expect(() => checkFactoryResult(c, f2, s2), throwsA(refuses(why)));
    });

    test('a value that is not a law, and a future, are errors', () {
      expect(
        () => checkFactoryResult(null, null, Set<Law>.identity()),
        throwsA(
          refuses(
            'factory: the factory must return a new object of a class that extends Law, got null',
          ),
        ),
      );
      expect(
        () => checkFactoryResult(5, null, Set<Law>.identity()),
        throwsA(
          refuses(
            'factory: the factory must return a new object of a class that extends Law, got 5',
          ),
        ),
      );
      expect(
        () => checkFactoryResult(
          Future<Law>.value(OkLaw()),
          null,
          Set<Law>.identity(),
        ),
        throwsA(
          refuses(
            'factory: the factory must return a law object, not a future. Do not make the factory async',
          ),
        ),
      );
    });

    test(
      'callFactory: a throw becomes an error, a configuration error stays',
      () {
        expect(
          () => callFactory(
            () => throw StateError('boom'),
            null,
            Set<Law>.identity(),
          ),
          throwsA(
            refuses('factory: the factory threw StateError: Bad state: boom'),
          ),
        );
        expect(
          () => callFactory(() => Gen.int(2, 1), null, Set<Law>.identity()),
          throwsA(refuses('Gen.int(2, 1) needs min <= max')),
        );
        expect(callFactory(OkLaw.new, null, Set<Law>.identity()), isA<OkLaw>());
      },
    );
  });

  group('limits', () {
    test('runs and maxActions of 1 or more', () {
      expect(readLimit('runs', LimitLaw(runsValue: 1).runs), 1);
      expect(readLimit('maxActions', OkLaw().maxActions), 20);
      expect(
        readLimit('runs', LimitLaw(runsValue: 9223372036854775807).runs),
        9223372036854775807,
      );
    });

    test('0 and a negative number are errors', () {
      for (final v in [0, -1, -9223372036854775808]) {
        expect(
          () => readLimit('runs', LimitLaw(runsValue: v).runs),
          throwsA(
            refuses(
              'runs(): it must return a whole number of 1 or more, got $v',
            ),
          ),
        );
      }
      expect(
        () => readLimit('maxActions', LimitLaw(maxValue: 0).maxActions),
        throwsA(
          refuses(
            'maxActions(): it must return a whole number of 1 or more, got 0',
          ),
        ),
      );
    });

    test('a throw is an error', () {
      expect(
        () => readLimit('maxActions', () => throw RangeError('no')),
        throwsA(refuses('maxActions(): it threw RangeError: no')),
      );
    });
  });

  group('rejections', () {
    test('a list of predicates, empty by default', () {
      expect(readRejections(OkLaw()), isEmpty);
      final l = LimitLaw(fn: () => [reject<Rejected>()]);
      expect(readRejections(l).single(Rejected()), isTrue);
    });

    test('a throw is an error', () {
      expect(
        () => readRejections(LimitLaw(fn: () => throw StateError('x'))),
        throwsA(refuses('rejections(): it threw StateError: Bad state: x')),
      );
    });

    test('a configuration error from reject stays as it is', () {
      expect(
        () => readRejections(LimitLaw(fn: () => [reject<Object>()])),
        throwsA(isA<ConfigurationError>()),
      );
    });
  });

  group('actions', () {
    test('one or more actions with different names', () {
      final l = ActionsLaw(() => [a('a', {}), a('b', {})]);
      expect(readActions(l).map((x) => x.name), ['a', 'b']);
    });

    test('no action is an error', () {
      expect(
        () => readActions(ActionsLaw(() => [])),
        throwsA(
          refuses(
            'actions(): it returned no action. A law needs at least one action',
          ),
        ),
      );
    });

    test('two actions with the same name are an error', () {
      expect(
        () => readActions(ActionsLaw(() => [a('go', {}), a('go', {})])),
        throwsA(refuses('actions(): two actions have the name go')),
      );
    });

    test('a throw is an error, a configuration error stays as it is', () {
      expect(
        () => readActions(ActionsLaw(() => throw StateError('x'))),
        throwsA(refuses('actions(): it threw StateError: Bad state: x')),
      );
      expect(
        () => readActions(ActionsLaw(() => [a('', {})])),
        throwsA(refuses('an action name must be a non-empty string, got ""')),
      );
    });
  });

  group('when conditions', () {
    test('a condition result of true or false', () {
      expect(checkCondition('open', true), isTrue);
      expect(checkCondition('open', false), isFalse);
    });

    test('anything else, also a future, is an error', () {
      for (final (v, shown) in [
        (1, '1'),
        (Future<bool>.value(true), 'a future'),
        (null, 'null'),
      ]) {
        expect(
          () => checkCondition('open', v),
          throwsA(
            refuses(
              'action open: the condition returned $shown. A condition must return true or false synchronously',
            ),
          ),
        );
      }
    });
  });

  group('computed choice lists', () {
    test('a list, also an empty one', () {
      expect(checkList('cancel', 'id', <int>[]), isEmpty);
      expect(checkList('cancel', 'id', [1, 2]), [1, 2]);
    });

    test('anything else, also a future, is an error', () {
      expect(
        () => checkList('cancel', 'id', {1}),
        throwsA(
          refuses(
            'action cancel, input id: the computed list returned a set. A computed list must return a list synchronously',
          ),
        ),
      );
      expect(
        () => checkList('cancel', 'id', Future<List<int>>.value([])),
        throwsA(
          refuses(
            'action cancel, input id: the computed list returned a future. A computed list must return a list synchronously',
          ),
        ),
      );
      expect(
        () => checkList('cancel', 'id', null),
        throwsA(
          refuses(
            'action cancel, input id: the computed list returned null. A computed list must return a list synchronously',
          ),
        ),
      );
    });
  });

  group('declaration stability', () {
    List<Action> base() => [
          a('a', {
            'n': Gen.int(0, 3),
            'c': Gen.choice([1, 2]),
            'f': Gen.choice(() => [1]),
          }),
          a('b', {}),
        ];
    final first = declarations(base());
    const why =
        'The declarations must be the same in every run. A value that changes belongs in Gen.choice(() => ...)';
    const firstText =
        'a(n: Gen.int(0, 3), c: Gen.choice(2 values), f: Gen.choice(function))';

    test('the texts name every input and the condition', () {
      expect(first.texts, [firstText, 'b()']);
      expect(declarations([a('b', {}).when(() => true)]).texts, [
        'b().when(...)',
      ]);
    });

    test('new values of a list, and another computed list, are the same', () {
      expect(
        () => checkSame(
          first,
          declarations([
            a('a', {
              'n': Gen.int(0, 3),
              'c': Gen.choice(<Object?>['x', null]),
              'f': Gen.choice(() => [5, 6, 7]),
            }),
            a('b', {}),
          ]),
        ),
        returnsNormally,
      );
    });

    test('another order, another number of actions', () {
      expect(
        () => checkSame(first, declarations([base()[1], base()[0]])),
        throwsA(
          refuses(
            'actions(): the actions were [a, b] in the first run, now [b, a]. $why',
          ),
        ),
      );
      expect(
        () => checkSame(first, declarations([base()[0]])),
        throwsA(
          refuses(
            'actions(): the actions were [a, b] in the first run, now [a]. $why',
          ),
        ),
      );
    });

    test('another input name, range, kind, list length or list kind', () {
      Map<String, InputGen> inputs({
        String n = 'n',
        InputGen? gen,
        Object c = const [1, 2],
      }) =>
          {
            n: gen ?? Gen.int(0, 3),
            'c': Gen.choice(c),
            'f': Gen.choice(() => [1]),
          };
      final table = {
        'a(m: Gen.int(0, 3), c: Gen.choice(2 values), f: Gen.choice(function))':
            inputs(n: 'm'),
        'a(n: Gen.int(0, 4), c: Gen.choice(2 values), f: Gen.choice(function))':
            inputs(gen: Gen.int(0, 4)),
        'a(n: Gen.bool(), c: Gen.choice(2 values), f: Gen.choice(function))':
            inputs(gen: Gen.bool()),
        'a(n: Gen.int(0, 3), c: Gen.choice(3 values), f: Gen.choice(function))':
            inputs(c: const [1, 2, 3]),
        'a(n: Gen.int(0, 3), c: Gen.choice(function), f: Gen.choice(function))':
            inputs(c: () => [1, 2]),
      };
      table.forEach((now, ins) {
        expect(
          () => checkSame(first, declarations([a('a', ins), base()[1]])),
          throwsA(
            refuses(
              'actions(): action a was $firstText in the first run, now $now. $why',
            ),
          ),
          reason: now,
        );
      });
    });

    test('a condition added in a later run', () {
      expect(
        () => checkSame(
          first,
          declarations([base()[0], a('b', {}).when(() => true)]),
        ),
        throwsA(
          refuses(
            'actions(): action b was b() in the first run, now b().when(...). $why',
          ),
        ),
      );
    });

    test('a name with a line break is not two names', () {
      final broken = declarations([a('a\nb', {})]);
      expect(
        () => checkSame(broken, declarations([a('a', {}), a('b', {})])),
        throwsA(
          refuses(
            'actions(): the actions were [a\nb] in the first run, now [a, b]. $why',
          ),
        ),
      );
    });
  });

  group('ConfigurationError', () {
    test('names the place, outer first, and within adds an outer place', () {
      final e = ConfigurationError('bad', ['action go']);
      expect(e.message, '${prefix}action go: bad');
      expect(e.what, 'bad');
      final w = e.within('law wallet');
      expect(w.message, '${prefix}law wallet, action go: bad');
      expect(w.where, ['law wallet', 'action go']);
      expect(ConfigurationError('bad').message, '${prefix}bad');
    });
  });
}

class _ConstLaw extends OkLaw {
  const _ConstLaw();
}
