// An explicit dart:core import removes the implicit one, so both forms are needed.
// Inside `Gen`, the members `int` and `bool` hide the types, so the code there uses `core.int`.
import 'dart:core';
import 'dart:core' as core;

import 'errors.dart';

sealed class Spec {
  const Spec();
}

final class IntSpec extends Spec {
  const IntSpec(this.min, this.max);
  final core.int min;
  final core.int max;
}

final class BoolSpec extends Spec {
  const BoolSpec();
}

final class StringSpec extends Spec {
  const StringSpec();
}

/// A fixed list, or a function that computes the list during a run. Exactly one of the two is set.
final class ChoiceSpec extends Spec {
  const ChoiceSpec.fixed(List<Object?> this.list) : fn = null;
  const ChoiceSpec.computed(Object? Function() this.fn) : list = null;
  final List<Object?>? list;
  final Object? Function()? fn;
}

/// Describes the values of one input. Only `Gen` creates one. `spec` is internal: do not use it in a law.
final class InputGen {
  const InputGen._(this.spec);
  final Spec spec;
}

/// The text of a generator in configuration error messages, for example `Gen.int(0, 10)`.
String genText(Spec s) => switch (s) {
      IntSpec(:final min, :final max) => 'Gen.int($min, $max)',
      BoolSpec() => 'Gen.bool()',
      StringSpec() => 'Gen.string()',
      ChoiceSpec(:final list) => list == null
          ? 'Gen.choice(function)'
          : 'Gen.choice(${list.length} values)',
    };

abstract final class Gen {
  /// A whole number from `min` to `max`, both included. The range can be the whole 64-bit range.
  static InputGen int(core.int min, core.int max) {
    if (min > max) {
      throw ConfigurationError('Gen.int($min, $max) needs min <= max');
    }
    return InputGen._(IntSpec(min, max));
  }

  static InputGen bool() => const InputGen._(BoolSpec());

  static InputGen string() => const InputGen._(StringSpec());

  /// One entry of a list, or of a list that a function computes during a run. A fixed list is copied.
  /// The function takes no argument and must return a list at once, not a Future. The run checks what it returns.
  static InputGen choice(Object valuesOrFn) {
    if (valuesOrFn is Object? Function()) {
      return InputGen._(ChoiceSpec.computed(valuesOrFn));
    }
    if (valuesOrFn is! List<Object?>) {
      throw ConfigurationError(
        'Gen.choice(a ${valuesOrFn.runtimeType}) needs a list or a function that returns a list',
      );
    }
    if (valuesOrFn.isEmpty) {
      throw ConfigurationError('Gen.choice([]) needs at least one value');
    }
    return InputGen._(ChoiceSpec.fixed(List.unmodifiable(valuesOrFn)));
  }
}
