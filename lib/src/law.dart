import 'dart:async';

import 'errors.dart';
import 'gen.dart';

/// One action of a law. `action` creates it and checks its parts. Its members are internal.
class Action {
  Action._(this.name, this.inputs, this.call);

  final String name;

  /// The inputs in declared order.
  final List<MapEntry<String, InputGen>> inputs;
  final FutureOr<void> Function(Map<String, Object?> args) call;

  /// The action is available only while this returns true. Set by `when`.
  bool Function()? cond;

  /// The action is available only while `cond` returns true. Call it once.
  Action when(bool Function() cond) {
    if (this.cond != null) {
      throw ConfigurationError(
        'when is called twice. Combine the conditions in one function',
        ['action $name'],
      );
    }
    this.cond = cond;
    return this;
  }
}

/// Declares an action. `inputs` are drawn in declared order, and `call` gets them by name.
Action action(
  String name,
  Map<String, InputGen> inputs,
  FutureOr<void> Function(Map<String, Object?> args) call,
) {
  if (name.isEmpty) {
    throw ConfigurationError(
      'an action name must be a non-empty string, got ""',
    );
  }
  return Action._(name, List.unmodifiable(inputs.entries), call);
}

/// Passed to `check`. A check that never calls `verify` verifies nothing.
class C {
  /// The number of verifications. Internal.
  int count = 0;

  /// The message of the first failed verification. Internal.
  String? failed;

  /// Set when the check settled. Later calls do not count. Internal.
  bool closed = false;

  void verify(bool ok, String message) {
    if (closed) return;
    count++;
    if (!ok) failed ??= message.isEmpty ? 'check failed' : message;
  }
}

/// True for a thrown value that the law accepts as a rejection.
typedef Rejection = bool Function(Object thrown);

/// A rejection of every error of type `E`, subclasses included. Use it in `rejections()`.
///
/// A `ConfigurationError` is never a rejection.
Rejection reject<E extends Object>() {
  if (E == Object || E == Never) {
    throw ConfigurationError(
      'reject needs a type argument that is not Object, such as reject<InvalidAmount>(). Object would accept every error',
      ['rejections()'],
    );
  }
  return (o) => o is! ConfigurationError && o is E;
}

abstract class Law {
  const Law();

  FutureOr<void> given();
  List<Action> actions();
  FutureOr<void> check(C c);

  List<Rejection> rejections() => const [];
  int runs() => 500;
  int maxActions() => 20;
  FutureOr<void> beforeRun() {}
  FutureOr<void> afterRun() {}
}
