import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/test.dart';

class InvalidAmount implements Exception {}

class InsufficientFunds implements Exception {}

/// A wallet with a bug: it rejects an overdraft only when `amount > balance + 1`.
class Wallet {
  int balance = 100;

  void deposit(int amount) {
    if (amount <= 0) throw InvalidAmount();
    balance += amount;
  }

  void withdraw(int amount) {
    if (amount <= 0) throw InvalidAmount();
    if (amount > balance + 1) throw InsufficientFunds();
    balance -= amount;
  }
}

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
  void check(C c) =>
      c.verify(wallet.balance >= 0, 'balance is ${wallet.balance}');

  @override
  List<Rejection> rejections() =>
      [reject<InvalidAmount>(), reject<InsufficientFunds>()];
}

void main() => lawTest(() => BalanceNeverNegativeLaw());
