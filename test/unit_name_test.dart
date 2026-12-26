import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/name.dart';
import 'package:test/test.dart';

Matcher configError(String message) => isA<ConfigurationError>().having(
      (e) => e.message,
      'message',
      'lexlegis: configuration error: $message',
    );

class BalanceNeverNegativeLaw extends Law {
  @override
  void given() {}
  @override
  List<Action> actions() => [];
  @override
  void check(C c) {}
}

class _HiddenLaw extends BalanceNeverNegativeLaw {}

class GenericLaw<T> extends BalanceNeverNegativeLaw {}

class Wallet extends BalanceNeverNegativeLaw {}

void main() {
  test('lawName: the golden table of the TypeScript package', () {
    const table = {
      'BalanceNeverNegativeLaw': 'balance_never_negative',
      'HTTPRetryLaw': 'http_retry',
      'OAuth2TokenLaw': 'o_auth2_token',
      'LoginTest': 'login_test',
      'Bylaw': 'bylaw',
      'Balance_NeverLaw': 'balance_never',
      'WalletLaw': 'wallet',
      'Wallet': 'wallet',
      'Foo2BarLaw': 'foo2_bar',
      'XMLHttpLaw': 'xml_http',
      'ABLaw': 'ab',
      'LawsuitLaw': 'lawsuit',
      'LawSuit': 'law_suit',
      'LawLaw': 'law',
      'aB': 'a_b',
      'a1B': 'a1_b',
      'A__BLaw': 'a__b',
      // A private class keeps its underscore, as `_` stays as written.
      '_HiddenLaw': '_hidden',
    };
    table.forEach((cls, want) => expect(lawName(cls), want, reason: cls));
  });

  test('lawName: an empty name, no name and a character outside the rule', () {
    const table = {
      'Law':
          'class Law: the law name is empty, because the class name is only Law',
      '': 'the law class has no name. Declare it as a named class, for example class WalletLaw extends Law',
      'Bad\$Law':
          'class Bad\$Law: a law class name can hold only ASCII letters, digits and _',
      'ÜberLaw':
          'class ÜberLaw: a law class name can hold only ASCII letters, digits and _',
      'FooLaw<int>':
          'class FooLaw<int>: a law class name can hold only ASCII letters, digits and _',
    };
    table.forEach(
      (cls, want) =>
          expect(() => lawName(cls), throwsA(configError(want)), reason: cls),
    );
  });

  test('lawNameOf: the runtime type of the law object', () {
    expect(lawNameOf(BalanceNeverNegativeLaw()), 'balance_never_negative');
    expect(lawNameOf(_HiddenLaw()), '_hidden');
    expect(lawNameOf(Wallet()), 'wallet');
  });

  test('lawNameOf: a generic law class is a configuration error', () {
    expect(
      () => lawNameOf(GenericLaw<int>()),
      throwsA(
        configError(
          'class GenericLaw<int>: a law class name can hold only ASCII letters, digits and _',
        ),
      ),
    );
  });
}
