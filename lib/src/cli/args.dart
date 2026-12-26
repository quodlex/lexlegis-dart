class Options {
  const Options({this.json, this.law, this.timeout = defaultTimeout});
  final String? json;
  final String? law;

  /// The limit of the whole run in seconds. 0 means no limit.
  final int timeout;
}

const defaultTimeout = 600;

const usage =
    'usage: lexlegis [--json=<file>] [--law=<name>] [--timeout=<seconds>]';

/// A wrong command line. The message says what is wrong.
class UsageError implements Exception {
  UsageError(this.message);
  final String message;

  @override
  String toString() => message;
}

const _known = {'json', 'law', 'timeout'};

/// Parses the command line. Only the form `--option=value` is accepted, once for each option, with a value that is not
/// empty.
Options parseOptions(List<String> args) {
  final values = <String, String>{};
  for (final a in args) {
    if (a == '--') throw UsageError('the argument "--" is not accepted');
    if (!a.startsWith('--')) {
      throw UsageError(
        a.startsWith('-')
            ? 'unknown option $a'
            : 'the argument "$a" is not accepted, there is no positional argument',
      );
    }
    final eq = a.indexOf('=');
    final name = a.substring(2, eq < 0 ? null : eq);
    if (!_known.contains(name)) throw UsageError('unknown option --$name');
    if (eq < 0) {
      throw UsageError('option --$name needs the form --$name=<value>');
    }
    if (values.containsKey(name)) {
      throw UsageError('option --$name is repeated');
    }
    final value = a.substring(eq + 1);
    if (value.isEmpty) throw UsageError('option --$name needs a value');
    values[name] = value;
  }
  final t = values['timeout'];
  // `int.tryParse` accepts a sign and gives null for a number above 2^63 - 1.
  final seconds = t == null
      ? defaultTimeout
      : (RegExp(r'^[0-9]+$').hasMatch(t) ? int.tryParse(t) : null);
  if (seconds == null) {
    throw UsageError(
        'option --timeout needs a whole number of seconds, 0 or more');
  }
  return Options(json: values['json'], law: values['law'], timeout: seconds);
}
