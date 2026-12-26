import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/thrown.dart';
import 'package:test/test.dart';

Matcher configError(String message) => isA<ConfigurationError>().having(
      (e) => e.message,
      'message',
      'lexlegis: configuration error: $message',
    );

class DefaultsLaw extends Law {
  @override
  void given() {}
  @override
  List<Action> actions() => [];
  @override
  void check(C c) {}
}

class InvalidAmount implements Exception {}

class InvalidSub extends InvalidAmount {}

void main() {
  test('Law: defaults', () {
    final l = DefaultsLaw();
    expect(l.rejections(), isEmpty);
    expect(l.runs(), 500);
    expect(l.maxActions(), 20);
    expect(l.beforeRun(), isNull);
    expect(l.afterRun(), isNull);
  });

  test('Law: a subclass can have a const constructor', () {
    expect(const _ConstLaw(), isA<Law>());
  });

  test('action: keeps the name, the inputs in declared order and the call', () {
    void call(Map<String, Object?> a) {}
    final a = action('withdraw', {'b': Gen.bool(), 'a': Gen.int(0, 3)}, call);
    expect(a.name, 'withdraw');
    expect(a.inputs.map((e) => e.key), ['b', 'a']);
    expect(a.call, same(call));
    expect(a.cond, isNull);
    expect(action('go', {}, (_) {}).inputs, isEmpty);
  });

  test('action: an empty name is a configuration error', () {
    expect(
      () => action('', {}, (_) {}),
      throwsA(configError('an action name must be a non-empty string, got ""')),
    );
  });

  test('action: the inputs are a copy, so a later change has no effect', () {
    final inputs = {'n': Gen.bool()};
    final a = action('go', inputs, (_) {});
    inputs['m'] = Gen.bool();
    expect(a.inputs.length, 1);
  });

  test('when: keeps the condition once, and a second call is an error', () {
    bool cond() => true;
    final a = action('go', {}, (_) {});
    expect(a.when(cond), same(a));
    expect(a.cond, same(cond));
    expect(
      () => a.when(() => false),
      throwsA(
        configError(
          'action go: when is called twice. Combine the conditions in one function',
        ),
      ),
    );
    expect(a.cond, same(cond));
  });

  test('reject: matches by type, with subclasses', () {
    final r = reject<InvalidAmount>();
    expect(r(InvalidAmount()), isTrue);
    expect(r(InvalidSub()), isTrue);
    expect(r(StateError('x')), isFalse);
    expect(r(ConfigurationError('x')), isFalse);
  });

  test('reject: Object, Never and no type argument are configuration errors',
      () {
    const why =
        'rejections(): reject needs a type argument that is not Object, such as reject<InvalidAmount>(). Object would accept every error';
    expect(() => reject<Object>(), throwsA(configError(why)));
    expect(() => reject<Never>(), throwsA(configError(why)));
    // ignore: inference_failure_on_function_invocation
    expect(() => reject(), throwsA(configError(why)));
  });

  test(
    'reject: never matches a ConfigurationError, even for ConfigurationError',
    () {
      expect(reject<Error>()(ConfigurationError('x')), isFalse);
      expect(reject<Error>()(StateError('x')), isTrue);
    },
  );

  test('C.verify: counts every verification and keeps the first failure', () {
    final c = C();
    expect([c.count, c.failed], [0, null]);
    c.verify(true, 'fine');
    expect([c.count, c.failed], [1, null]);
    c.verify(false, 'first');
    c.verify(false, 'second');
    c.verify(true, 'third');
    expect([c.count, c.failed], [4, 'first']);
  });

  test('C.verify: an empty message becomes check failed', () {
    final c = C()..verify(false, '');
    expect(c.failed, 'check failed');
  });

  test('C.verify: a closed check ignores later calls', () {
    final c = C()..verify(false, 'first');
    c.closed = true;
    c.verify(false, 'late');
    c.verify(true, 'late');
    expect([c.count, c.failed], [1, 'first']);
  });

  test('show: a short text of a wrong value', () {
    expect(show('a"b'), r'"a\"b"');
    expect(show(null), 'null');
    expect(show(5), '5');
    expect(show(1.5), '1.5');
    expect(show(true), 'true');
    expect(show(() {}), 'a function');
    expect(show(Future<int>.value(1)), 'a future');
    expect(show([1]), 'a list');
    expect(show({1}), 'a set');
    expect(show({1: 2}), 'a map');
    expect(show(InvalidAmount()), 'an object (InvalidAmount)');
    expect(show(_Hostile()), 'an object (_Hostile)');
  });

  test('describeThrown: the type and the text, and it never throws', () {
    expect(describeThrown(StateError('boom')), 'StateError: Bad state: boom');
    expect(describeThrown(_Plain('boom')), '_Plain: boom');
    expect(describeThrown(5), 'int: 5');
    expect(describeThrown(_Hostile()), '_Hostile: (value cannot be shown)');
  });
}

class _ConstLaw extends Law {
  const _ConstLaw();
  @override
  void given() {}
  @override
  List<Action> actions() => [];
  @override
  void check(C c) {}
}

class _Plain {
  _Plain(this.m);
  final String m;
  @override
  String toString() => '_Plain: $m';
}

class _Hostile {
  @override
  String toString() => throw StateError('no text');
}
