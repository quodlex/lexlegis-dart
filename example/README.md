# Example: the wallet law

`laws/wallet_test.dart` holds a wallet with a bug and a law that finds it. The wallet rejects an overdraft only when the amount is more than the balance plus 1, so a withdrawal can leave a balance of -1.

To run it, copy the folder `laws/` to the root of a project that depends on `lexlegis`, then run:

```sh
dart run lexlegis
```

The law fails with the reason `check`. The command prints the shortened steps and a line that replays the failure with `LEXLEGIS_SEED`. The exit code is 1. If you change `amount > balance + 1` to `amount > balance`, the law passes and the exit code is 0.
