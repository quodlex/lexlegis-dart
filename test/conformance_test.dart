// The wallet case and the 14 behavior cases of the specification. Each case runs the real command in a throwaway
// project. The test names start with the case name of the specification.
import 'dart:convert';

import 'package:test/test.dart';

import 'project.dart';

/// The case names of the specification, in the order of its table. `conformance` below must hold exactly these.
const specCases = [
  'Wallet',
  'Rejected action',
  'No verification',
  'Late verification',
  'Unexpected error',
  'Check after rejection',
  'Condition',
  'Hooks',
  'Failed hook',
  'Changed declaration',
  'No laws',
  'Partial run',
  'Selected law',
  'Other file',
  'Invalid seed',
];

const _imports = '''
import 'dart:io';

import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/test.dart';
''';

/// A law file. `body` holds the classes, and `cls` is the law class.
String src(String cls, String body) => '''
$_imports
$body

void main() {
  lawTest(() => $cls());
}
''';

const _wallet = '''
class InvalidAmount implements Exception {}

class InsufficientFunds implements Exception {}

class Wallet {
  int balance = 100;

  void deposit(int amount) {
    if (amount <= 0) throw InvalidAmount();
    balance += amount;
  }

  void withdraw(int amount) {
    if (amount <= 0) throw InvalidAmount();
    if (amount > balance + OVERDRAFT_LIMIT) throw InsufficientFunds();
    balance -= amount;
  }
}
''';

/// The wallet law. The faulty wallet rejects an overdraft only when `amount > balance + 1`.
String walletLaw({required bool faulty}) => src('BalanceNeverNegativeLaw', '''
${_wallet.replaceAll('OVERDRAFT_LIMIT', faulty ? '1' : '0')}
class BalanceNeverNegativeLaw extends Law {
  late Wallet wallet;

  @override
  void given() => wallet = Wallet();

  @override
  List<Action> actions() {
    Map<String, InputGen> amount() => {'amount': Gen.int(-10, 200)};
    return [
      action('deposit', amount(), (a) => wallet.deposit(a['amount']! as int)),
      action('withdraw', amount(), (a) => wallet.withdraw(a['amount']! as int)),
    ];
  }

  @override
  void check(C c) => c.verify(wallet.balance >= 0, 'balance is \${wallet.balance}');

  @override
  List<Rejection> rejections() =>
      [reject<InvalidAmount>(), reject<InsufficientFunds>()];
}
''');

const _refused = 'class Refused implements Exception {}\n';

/// A law with the actions and the check that the body gives. Members are written as they are in a class.
String simple(String cls, String members) =>
    src(cls, '$_refused\nclass $cls extends Law {\n$members\n}\n');

const _given = '@override\n  void given() {}\n';
const _rejections =
    '@override\n  List<Rejection> rejections() => [reject<Refused>()];\n';

Map<String, Object?> _report(Project p, String file) =>
    jsonDecode(p.read(file)!) as Map<String, Object?>;

Map<String, Object?> _theLaw(Project p, String file) =>
    (_report(p, file)['laws']! as List<Object?>).single!
        as Map<String, Object?>;

List<Object?> _steps(Map<String, Object?> law) =>
    law['steps']! as List<Object?>;

/// The laws of the table, by case name. Each runs `dart test` through the command.
final conformance = <String, Future<void> Function()>{
  'Wallet': () async {
    final p = Project({'laws/wallet_test.dart': walletLaw(faulty: true)});
    // No LEXLEGIS_SEED: the library chooses the seed and reports it. The first run is the real command process.
    final r = await p.spawn(['--json=r.json'], seeded: false);
    expect(r.code, 1, reason: r.err);
    final l = _theLaw(p, 'r.json');
    expect(l['name'], 'balance_never_negative');
    expect(l['status'], 'failed');
    expect(l['reason'], 'check');
    expect(l['message'], 'balance is -1');
    final last = _steps(l).last! as Map<String, Object?>;
    expect(last['action'], 'withdraw');
    expect(last['rejected'], false);
    // A second execution with the reported seed gives the same steps and the same output.
    final seed = '${l['seed']}';
    expect(l['seed'], isA<int>());
    expect(seed, isNot('1'), reason: 'the library chose the seed');
    expect(r.out, contains('seed $seed'));
    final again = await p.run(
        ['--law=balance_never_negative', '--json=r2.json'],
        env: {'LEXLEGIS_SEED': seed});
    expect(again.code, 1);
    expect(again.out, r.out);
    expect(_steps(_theLaw(p, 'r2.json')), _steps(l));
    final same = await p.run(['--json=r3.json'], env: {'LEXLEGIS_SEED': seed});
    expect(same.out, again.out);
    expect(r.out, contains('replay: LEXLEGIS_SEED=$seed dart run lexlegis'));
  },
  'Rejected action': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
$_given
  @override
  List<Action> actions() => [
        action('open', {}, (a) {}),
        action('close', {}, (a) => throw Refused()),
      ];

  @override
  void check(C c) => c.verify(true, 'ok');

  $_rejections'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 1, reason: r.err);
    final l = _theLaw(p, 'r.json');
    expect(l['status'], 'failed');
    expect(l['reason'], 'vacuous');
    expect(_steps(l), isEmpty);
  },
  'No verification': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
$_given
  @override
  List<Action> actions() => [action('go', {}, (a) {})];

  @override
  void check(C c) {}'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 1, reason: r.err);
    final l = _theLaw(p, 'r.json');
    expect(l['status'], 'failed');
    expect(l['reason'], 'vacuous');
  },
  'Late verification': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
var n = 0;
  @override
  void given() => n = 0;

  @override
  List<Action> actions() => [action('add', {}, (a) => n += 1)];

  @override
  void check(C c) {
    if (n > 0) c.verify(true, 'ok');
  }'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 0, reason: r.err);
    expect(_theLaw(p, 'r.json')['status'], 'passed');
  },
  'Unexpected error': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
$_given
  @override
  List<Action> actions() => [action('explode', {}, (a) => throw StateError('x'))];

  @override
  void check(C c) => c.verify(true, 'ok');

  $_rejections'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 1, reason: r.err);
    final l = _theLaw(p, 'r.json');
    expect(l['status'], 'failed');
    expect(l['reason'], 'error');
    final steps = _steps(l);
    expect(steps, hasLength(1));
    expect((steps.single! as Map<String, Object?>)['action'], 'explode');
  },
  'Check after rejection': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
var flag = false;
  @override
  void given() => flag = false;

  @override
  List<Action> actions() => [
        action('break', {}, (a) {
          flag = true;
          throw Refused();
        }),
      ];

  @override
  void check(C c) => c.verify(!flag, 'flag is set');

  $_rejections'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 1, reason: r.err);
    final l = _theLaw(p, 'r.json');
    expect(l['status'], 'failed');
    expect(l['reason'], 'check');
    final step = _steps(l).single! as Map<String, Object?>;
    expect(step['action'], 'break');
    expect(step['rejected'], true);
  },
  'Condition': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
var opened = false;
  @override
  void given() => opened = false;

  @override
  List<Action> actions() => [
        action('open', {}, (a) {
          if (opened) throw StateError('already open');
          opened = true;
        }).when(() => !opened),
        action('close', {}, (a) {
          if (!opened) throw StateError('already closed');
          opened = false;
        }).when(() => opened),
      ];

  @override
  void check(C c) => c.verify(true, 'ok');'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 0, reason: r.err);
    expect(_theLaw(p, 'r.json')['status'], 'passed');
  },
  'Hooks': () async {
    // The runs use new law objects, so each hook appends a line to a file that the test reads afterwards.
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
$_given
  @override
  List<Action> actions() => [action('go', {}, (a) {})];

  @override
  void check(C c) => c.verify(true, 'ok');

  @override
  void beforeRun() =>
      File('before.txt').writeAsStringSync('x\\n', mode: FileMode.append);

  @override
  void afterRun() =>
      File('after.txt').writeAsStringSync('x\\n', mode: FileMode.append);'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 0, reason: r.err);
    final runs = _theLaw(p, 'r.json')['runs']! as int;
    final before = p.read('before.txt')!.split('\n').length - 1;
    final after = p.read('after.txt')!.split('\n').length - 1;
    expect(before, after);
    expect(before, greaterThanOrEqualTo(runs));
  },
  'Failed hook': () async {
    final p = Project({
      'laws/a_test.dart': simple('ALaw', '''
$_given
  @override
  List<Action> actions() => [action('go', {}, (a) {})];

  @override
  void check(C c) => c.verify(true, 'ok');

  @override
  void beforeRun() => throw StateError('no database');

  @override
  void afterRun() => File('after.txt').writeAsStringSync('ran');'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 2);
    expect(p.read('after.txt'), 'ran');
    expect(p.read('r.json'), isNull);
  },
  'Changed declaration': () async {
    // The upper bound grows each time the law declares its actions, so the second run differs from the first.
    final p = Project({
      'laws/a_test.dart': src('ALaw', '''
int declared = 0;

class ALaw extends Law {
  @override
  void given() {}

  @override
  List<Action> actions() =>
      [action('go', {'n': Gen.int(0, 10 + declared++)}, (a) {})];

  @override
  void check(C c) => c.verify(true, 'ok');
}
'''),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 2, reason: r.err);
    expect(p.read('r.json'), isNull);
  },
  'No laws': () async {
    final p = Project({'laws/notes.txt': 'no law here'});
    final r = await p.run(['--json=r.json']);
    expect(r.code, 2);
    expect(p.read('r.json'), isNull);
  },
  'Partial run': () async {
    final p = Project({
      'laws/a_test.dart': aFails(name: 'AFails'),
      'laws/b_test.dart': law('BBroken', actions: '[]'),
    });
    final r = await p.run(['--json=r.json']);
    expect(r.code, 2);
    expect(p.read('r.json'), isNull);
    expect(r.out, contains('FAILED a_fails (check), seed 1, '));
    expect(r.out,
        contains('replay: LEXLEGIS_SEED=1 dart run lexlegis --law=a_fails'));
  },
  'Selected law': () async {
    final p = Project({
      'laws/a_test.dart': law(aPasses),
      'laws/b_test.dart': aFails(name: 'BFails'),
    });
    final r = await p.run(['--law=a_passes', '--json=r.json']);
    expect(r.code, 0, reason: r.err);
    final laws = _report(p, 'r.json')['laws']! as List<Object?>;
    expect(laws.map((l) => (l! as Map<String, Object?>)['name']), ['a_passes']);
  },
  'Other file': () async {
    final p = Project({'laws/a_test.dart': law(aPasses, given: touchesMarker)});
    p.write('r.json', 'not a report');
    final r = await p.run(['--json=r.json']);
    expect(r.code, 2);
    expect(p.read('r.json'), 'not a report');
    expect(p.read('ran.txt'), isNull);
  },
  'Invalid seed': () async {
    final p = Project({'laws/a_test.dart': law(aPasses)});
    final r = await p.run(['--json=r.json'], env: {'LEXLEGIS_SEED': '-1'});
    expect(r.code, 2);
    expect(p.read('r.json'), isNull);
  },
};

void main() {
  test('the table covers the 15 case names of the specification', () {
    expect(conformance.keys.toList(), specCases);
    expect(specCases, hasLength(15));
  });

  for (final c in conformance.entries) {
    test('${c.key}: the conformance case of the specification', c.value,
        timeout: const Timeout(Duration(minutes: 5)));
  }

  group('The command as a process', () {
    test('exit 1 for the faulty wallet, with the report on standard output',
        () async {
      final p = Project({'laws/wallet_test.dart': walletLaw(faulty: true)});
      final r = await p.spawn(['--json=r.json']);
      expect(r.code, 1, reason: r.err);
      expect(
          r.out, startsWith('FAILED balance_never_negative (check), seed 1, '));
      expect(r.out, endsWith('1 law: 0 passed, 1 failed. Exit 1.\n'));
      expect(_theLaw(p, 'r.json')['status'], 'failed');
    });

    test('exit 0 for a passing law', () async {
      final p = Project({'laws/a_test.dart': law(aPasses)});
      final r = await p.spawn(['--json=r.json']);
      expect(r.code, 0, reason: r.err);
      expect(r.out, contains('PASSED a_passes, seed 1, 500 runs'));
      expect(r.err, '');
      expect(_theLaw(p, 'r.json')['status'], 'passed');
    });

    test('exit 2 for a project with no laws, and for a wrong option', () async {
      final p = Project({'laws/notes.txt': 'x'});
      final none = await p.spawn(['--json=r.json']);
      expect(none.code, 2);
      expect(none.out, '');
      expect(none.err, contains('lexlegis: no law file in laws/'));
      expect(p.read('r.json'), isNull);
      final bad = await p.spawn(['--nope=1']);
      expect(bad.code, 2);
      expect(bad.err, contains('usage: lexlegis'));
    });
  });

  group('Wallet', () {
    test('the fixed wallet passes with 500 runs', () async {
      final p = Project({'laws/wallet_test.dart': walletLaw(faulty: false)});
      final r = await p.run(['--json=r.json']);
      expect(r.code, 0, reason: r.err);
      final l = _theLaw(p, 'r.json');
      expect(l['status'], 'passed');
      expect(l['runs'], 500);
    });

    test('the largest seed, 2^63-1, works', () async {
      final p = Project({'laws/wallet_test.dart': walletLaw(faulty: true)});
      final r = await p.run(['--json=r.json'],
          env: {'LEXLEGIS_SEED': '9223372036854775807'});
      expect(r.code, 1, reason: r.err);
      expect(_theLaw(p, 'r.json')['seed'], 9223372036854775807);
    });
  });
}
