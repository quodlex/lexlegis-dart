# What a verification is

A law must verify something. A law that verifies nothing in any run fails as vacuous (it checked no rule). This page says what counts as a verification in Dart.

## Use `c.verify`

Call `c.verify(ok, message)` in `check`.

```dart
@override
void check(C c) => c.verify(wallet.balance >= 0, 'balance is ${wallet.balance}');
```

- `c.verify(true, message)` is a passed verification.
- `c.verify(false, message)` is a failed verification. The check keeps running. The library keeps the first failed message.
- The first argument must be exactly a `bool`. Any other value is a configuration error. A `Future` there usually means a missing `await`.
- After `check` ends, later calls of `c.verify` are ignored.

## What else counts

- A thrown `AssertionError` is a failed verification with reason `check`. This also holds when code of your application throws it inside `check`.
- A thrown value whose type is named `TestFailure` is a failed verification with reason `check`. A failed `expect` throws a `TestFailure`. The library matches the name, so its core does not import `package:test`.
- The message is the `message` of the `AssertionError` or the `TestFailure`. The library never uses `toString`, because it holds a file path that differs on each machine.
- Any other thrown value in `check` has reason `error`, also after a failed `c.verify`.

## What does not count

A passing `expect` is not a verification. `package:matcher` has no counter that the library can read. A law with only passing `expect` calls is vacuous, and the message says so:

> Call c.verify in check. A passing expect is not a verification.

Use `c.verify` for each rule. You can still use `expect` for extra detail, because a failed `expect` fails the law.

## When the library judges a law vacuous

- The library judges vacuity only if no run failed. A failure from another cause is reported instead.
- A run in which a check verifies nothing is allowed. The law is vacuous only if no check verifies anything in any run.
- An action that no run accepted makes the law vacuous. An action is accepted if the library called it and it did not raise a rejection. An action that is never available is never accepted. An action that is always available but always raises a rejection is not accepted either.
