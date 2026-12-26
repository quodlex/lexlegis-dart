import 'errors.dart';
import 'gen.dart';
import 'law.dart';
import 'thrown.dart';

/// Calls `read`. A throw that is not a configuration error becomes one, at `place`.
T _read<T>(String place, T Function() read) {
  try {
    return read();
  } on ConfigurationError {
    rethrow;
  } catch (e) {
    throw ConfigurationError('it threw ${describeThrown(e)}', [place]);
  }
}

/// Checks one factory result. `seen` holds every earlier result (by identity), `first` the result at registration.
Law checkFactoryResult(Object? value, Law? first, Set<Law> seen) {
  const at = ['factory'];
  if (value is Future) {
    throw ConfigurationError(
      'the factory must return a law object, not a future. Do not make the factory async',
      at,
    );
  }
  if (value is! Law) {
    throw ConfigurationError(
      'the factory must return a new object of a class that extends Law, got ${show(value)}',
      at,
    );
  }
  if (first != null && value.runtimeType != first.runtimeType) {
    throw ConfigurationError(
      'the factory returned an object of class ${value.runtimeType}, but of class ${first.runtimeType} at registration. It must always return the same class',
      at,
    );
  }
  if (!seen.add(value)) {
    throw ConfigurationError(
      'the factory returned the same object twice. It must return a new object on each call',
      at,
    );
  }
  return value;
}

/// Calls the factory. A throw is a configuration error.
Law callFactory(Object? Function() factory, Law? first, Set<Law> seen) {
  final Object? value;
  try {
    value = factory();
  } on ConfigurationError {
    rethrow;
  } catch (e) {
    throw ConfigurationError('the factory threw ${describeThrown(e)}', [
      'factory',
    ]);
  }
  return checkFactoryResult(value, first, seen);
}

/// Reads `runs()` or `maxActions()`: a whole number of 1 or more. `m` is `runs` or `maxActions`.
int readLimit(String m, int Function() read) {
  final v = _read('$m()', read);
  if (v < 1) {
    throw ConfigurationError(
      'it must return a whole number of 1 or more, got $v',
      ['$m()'],
    );
  }
  return v;
}

List<Rejection> readRejections(Law law) =>
    _read('rejections()', law.rejections);

/// Reads `actions()`: one or more actions with different names.
List<Action> readActions(Law law) =>
    checkActions(_read('actions()', law.actions));

/// Checks the list that `actions()` returned: one or more actions with different names.
List<Action> checkActions(List<Action> v) {
  const at = ['actions()'];
  if (v.isEmpty) {
    throw ConfigurationError(
      'it returned no action. A law needs at least one action',
      at,
    );
  }
  final names = <String>{};
  for (final a in v) {
    if (!names.add(a.name)) {
      throw ConfigurationError('two actions have the name ${a.name}', at);
    }
  }
  return v;
}

/// The declarations of the actions, to compare with the first run.
class Declarations {
  Declarations(this.names, this.texts);
  final List<String> names;
  final List<String> texts;
}

Declarations declarations(List<Action> actions) => Declarations(
      [for (final a in actions) a.name],
      [
        for (final a in actions)
          '${a.name}(${a.inputs.map((e) => '${e.key}: ${genText(e.value.spec)}').join(', ')})'
              '${a.cond == null ? '' : '.when(...)'}',
      ],
    );

/// Throws if `now` differs from the declarations of the first run.
void checkSame(Declarations first, Declarations now) {
  const at = ['actions()'];
  const why =
      'The declarations must be the same in every run. A value that changes belongs in Gen.choice(() => ...)';
  final n = first.names.length;
  if (n != now.names.length ||
      [for (var i = 0; i < n; i++) first.names[i] != now.names[i]]
          .contains(true)) {
    throw ConfigurationError(
      'the actions were [${first.names.join(', ')}] in the first run, now [${now.names.join(', ')}]. $why',
      at,
    );
  }
  final i = [for (var k = 0; k < n; k++) first.texts[k] != now.texts[k]]
      .indexOf(true);
  if (i >= 0) {
    throw ConfigurationError(
      'action ${first.names[i]} was ${first.texts[i]} in the first run, now ${now.texts[i]}. $why',
      at,
    );
  }
}

/// The result of a condition must be `true` or `false`. A future means an async condition.
bool checkCondition(String name, Object? v) {
  if (v is! bool) {
    throw ConfigurationError(
      'the condition returned ${show(v)}. A condition must return true or false synchronously',
      ['action $name'],
    );
  }
  return v;
}

/// The result of a computed list must be a list. A future means an async function.
List<Object?> checkList(String name, String input, Object? v) {
  if (v is! List) {
    throw ConfigurationError(
      'the computed list returned ${show(v)}. A computed list must return a list synchronously',
      ['action $name', 'input $input'],
    );
  }
  return v;
}
