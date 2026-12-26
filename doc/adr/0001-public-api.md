# ADR: Public API

## Status

ACCEPTED (2026-12-24). The parts that are not built yet are PROPOSED until their phase ends.

## RACI

| Who | Role | RACI |
| --- | --- | --- |
| Project owner | Author and sole engineer | R, A |

## Context

The specification names the parts of a library (`Law`, `given`, `actions`, `action`, `when`, `check`, `rejections`, `runs`, `maxActions`, `beforeRun`, `afterRun`, `Gen.int`, `Gen.bool`, `Gen.string`, `Gen.choice`). All of these names are already lowerCamelCase, so Dart keeps them exactly. The TypeScript package lists a class in `rejections()`. Dart cannot test a `Type` value with `is`. A hook, a condition or an action call can be asynchronous. Inside a class named `Gen`, a static member named `int` or `bool` hides the core type of the same name.

## Decision

### Names and shape

```dart
abstract class Law {
  FutureOr<void> given();
  List<Action> actions();
  FutureOr<void> check(C c);
  List<Rejection> rejections() => const [];
  int runs() => 500;
  int maxActions() => 20;
  FutureOr<void> beforeRun() {}
  FutureOr<void> afterRun() {}
}

typedef Rejection = bool Function(Object thrown);
Rejection reject<E extends Object>();

Action action(String name, Map<String, InputGen> inputs, FutureOr<void> Function(Map<String, Object?> args) call);
```

- `lib/lexlegis.dart` exports `Law`, `Action`, `action`, `C`, `Gen`, `InputGen`, `Rejection`, `reject`, `ConfigurationError` and `HookError`. It imports no test runner.
- `Law` has a `const` constructor, so a law class can be `const`.
- `lib/test.dart` exports `lawTest(factory)` and is the only file that imports `package:test`.
- The `lexlegis` command is the executable `bin/lexlegis.dart`, started with `dart run lexlegis`.

### Rejections

- `rejections()` returns a list of predicates. `reject<E>()` makes one with `is`, so a subclass of `E` matches. The library does not follow causes.
- `reject()` with no type argument infers `Object`, which would turn every error into a rejection. `reject<E>()` throws a `ConfigurationError` when `E` is `Object`, `dynamic` or `Never`. The lint `strict-inference` also finds this at analysis time.
- A rejection counts only when an action throws it. A `ConfigurationError` is never a rejection.

### Verification

- `c.verify(bool ok, String message)` takes a `bool`. A `Future<bool>` there is a compile error, so the missing `await` of a verification is found at analysis time and needs no runtime check.

### Arguments

- `call` gets a `Map<String, Object?>` in declared order. The user casts each value, for example `args['amount'] as int`. Typed helpers are outside version 0.1.

### Asynchronous code

- `given`, `call`, `check`, `beforeRun` and `afterRun` can return a `Future`. The engine awaits it.
- A condition (`when`) and a computed choice list must return at once. If either returns a `Future`, that is a configuration error.
- Dart cannot detect a hook `Future` that nobody awaits. The guide says so, and the lint `unawaited_futures` is on in `analysis_options.yaml`.
- Each law runs inside `runZonedGuarded`. An uncaught asynchronous error during a call has reason `error`. An error after the law ended is not attributable. The command then sees a failed test with no failed record and exits with 2 (ADR 0004).

### Generators

- `Gen.int(core.int min, core.int max)`, `Gen.bool()`, `Gen.string()` and `Gen.choice(Object valuesOrFn)`.
- `lib/src/gen.dart` imports `dart:core` twice: `import 'dart:core';` and `import 'dart:core' as core;`. The prefixed import alone removes the implicit one, and then `String` and `Object` stop resolving. Inside `Gen`, the code uses `core.int` and `core.bool`.
- `Gen.choice` takes a `List` (copied, not empty) or a function with no argument that returns a `List`. It has no type parameter, because `strict-inference` rejects a parameter that nothing can infer. Any other value is a configuration error.
- `Gen.int` takes any 64-bit range. `min > max` is a configuration error. The message names both arguments.
- `InputGen` has a private constructor, so only `Gen` creates one. Its `spec` member is internal.

### Law names

- The name is `runtimeType.toString()`. One final `Law` is removed, two snake-case rules apply, and the result is lowercase, as in the TypeScript package and its golden table.
- The name must match `^\w+$`. A generic class such as `Foo<int>`, an empty name, or a name with another character is a configuration error. A private class such as `_FooLaw` keeps its underscore, so its name is `_foo`.
- The VM keeps class names, so the names are stable. dart2js is not supported.

### Factory rules

- `lawTest(factory)` calls the factory once at registration to get the name, and once at the start of the test to read `runs()`, `maxActions()` and `rejections()`. These two calls are not runs and call no hook. After that it calls the factory once for each run.
- The factory must return a new `Law` of the same `runtimeType` every time. The same instance twice is a configuration error, found with an `Expando`. A `const` law object returned twice is the same instance, so it is a configuration error too. The guide says to return `XLaw()` from a closure, not a shared object.

### Configuration errors

Each of these is a `ConfigurationError`, with a message that starts with `lexlegis: configuration error:` and names the law, the action or the input:

- an empty `actions()`;
- two actions with the same name;
- `runs()` or `maxActions()` below 1;
- `Gen.int` with `min > max`;
- an empty fixed `Gen.choice` list, or a value that is not a list or a function;
- `when` set twice for one action;
- a `Future` from a condition or from a computed choice list;
- `reject<E>()` with `E` of `Object` or `Never`;
- a declaration that changes between runs (action names, input names and kinds, ranges, the length of a fixed list);
- a wrong factory result (not a `Law`, a different `runtimeType`, the same instance twice);
- an unusable law name;
- a wrong `LEXLEGIS_SEED`.

An error in `given` is not a `ConfigurationError` and not a hook failure. It fails the law with reason `error` and no steps.

## Consequences

- A user writes `[reject<InvalidAmount>()]` where TypeScript writes `[InvalidAmount]`. The README and the guide show the form.
- The core stays free of `package:test`, so the command can load a law without a runner.
- `Gen.choice` loses static element types. A user casts the value in `call`, as for every other argument.
- A user who needs a different law name has no option in version 0.1.
