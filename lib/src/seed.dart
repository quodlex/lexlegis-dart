import 'dart:convert';
import 'dart:math';

import 'errors.dart';

const maxSeed = 9223372036854775807;

final _digits = RegExp(r'^[0-9]+$');

/// The value of LEXLEGIS_SEED: ASCII digits only, from 0 to 2^63 - 1. Leading zeros are valid.
///
/// The digits check comes first, because `int.parse` also accepts a sign.
int parseSeed(String s) {
  // On the VM, `tryParse` gives null for a number above 2^63 - 1.
  final v = _digits.hasMatch(s) ? int.tryParse(s) : null;
  if (v == null) {
    throw ConfigurationError(
      'LEXLEGIS_SEED is ${jsonEncode(s)}, want ASCII '
      'digits only, a whole number from 0 to $maxSeed',
    );
  }
  return v;
}

/// The seed of an execution: LEXLEGIS_SEED if it is set (also when empty), or else `fresh` limited to 63 bits.
int readSeed(Map<String, String> env, [int Function()? fresh]) {
  final text = env['LEXLEGIS_SEED'];
  return text == null ? (fresh ?? _secure)() & maxSeed : parseSeed(text);
}

int _secure() {
  final r = Random.secure();
  return (r.nextInt(1 << 32) << 32) | r.nextInt(1 << 32);
}
