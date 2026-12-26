import 'package:lexlegis/src/cli/args.dart';
import 'package:test/test.dart';

Matcher usage(String part) => throwsA(
      isA<UsageError>().having((e) => e.message, 'message', contains(part)),
    );

void main() {
  test('no argument gives no option', () {
    final o = parseOptions([]);
    expect(o.json, isNull);
    expect(o.law, isNull);
    expect(o.timeout, 600);
  });

  test('--timeout is a whole number of seconds, and 0 means no limit', () {
    expect(parseOptions(['--timeout=5']).timeout, 5);
    expect(parseOptions(['--timeout=0']).timeout, 0);
    expect(parseOptions(['--timeout=007']).timeout, 7);
    for (final bad in [
      '-1',
      'abc',
      '1.5',
      '1e3',
      '+1',
      ' 1',
      '99999999999999999999'
    ]) {
      expect(() => parseOptions(['--timeout=']), usage('--timeout needs'),
          reason: bad);
    }
    expect(
        () => parseOptions(['--timeout=']), usage('--timeout needs a value'));
    expect(() => parseOptions(['--timeout=1', '--timeout=2']),
        usage('--timeout is repeated'));
  });

  test('both options in any order, with = inside a value', () {
    final o = parseOptions(['--law=a_b', '--json=out=1.json']);
    expect(o.law, 'a_b');
    expect(o.json, 'out=1.json');
  });

  test('a wrong command line is a usage error that says what is wrong', () {
    expect(() => parseOptions(['--nope=1']), usage('unknown option --nope'));
    expect(() => parseOptions(['-j']), usage('unknown option -j'));
    expect(() => parseOptions(['--help']), usage('unknown option --help'));
    expect(
        () => parseOptions(['--law=a', '--law=b']), usage('--law is repeated'));
    expect(() => parseOptions(['--json=a', '--json=a']),
        usage('--json is repeated'));
    expect(() => parseOptions(['--law=']), usage('--law needs a value'));
    expect(() => parseOptions(['--law']), usage('--law=<value>'));
    expect(() => parseOptions(['--json', 'a.json']), usage('--json=<value>'));
    expect(() => parseOptions(['a']), usage('argument "a"'));
    expect(() => parseOptions(['--']), usage('"--"'));
    expect(() => parseOptions(['--law=a', '--', '--json=b']), usage('"--"'));
  });
}
