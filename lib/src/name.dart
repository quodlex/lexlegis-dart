import 'dart:core';

import 'errors.dart';
import 'law.dart';

/// The law name of a class name: `BalanceNeverNegativeLaw` becomes `balance_never_negative`.
///
/// Only a final `Law` is removed, `_` stays as written, and only ASCII letters, digits and `_` are allowed.
String lawName(String className) {
  if (className.isEmpty) {
    throw ConfigurationError(
      'the law class has no name. Declare it as a named class, for example class WalletLaw extends Law',
    );
  }
  final where = ['class $className'];
  if (!RegExp(r'^\w+$').hasMatch(className)) {
    throw ConfigurationError(
      'a law class name can hold only ASCII letters, digits and _',
      where,
    );
  }
  final name = className
      .replaceFirst(RegExp(r'Law$'), '')
      .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}_${m[2]}')
      .replaceAllMapped(RegExp(r'([A-Z])(?=[A-Z][a-z])'), (m) => '${m[1]}_')
      .toLowerCase();
  if (name.isEmpty) {
    throw ConfigurationError(
      'the law name is empty, because the class name is only Law',
      where,
    );
  }
  return name;
}

/// The law name of a law object. A generic class, such as `FooLaw<int>`, is a configuration error.
String lawNameOf(Law law) => lawName(law.runtimeType.toString());
