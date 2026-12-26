import 'dart:async';

import 'package:lexlegis/lexlegis.dart';
import 'package:lexlegis/src/types.dart';

/// A law built from closures. The class name gives the law name `made`.
class MadeLaw extends Law {
  MadeLaw({
    required this.onActions,
    this.onGiven,
    this.onCheck,
    this.rejectionList = const [],
    this.runCount = 500,
    this.maxCount = 20,
    this.onBefore,
    this.onAfter,
  });

  final FutureOr<void> Function()? onGiven;
  final List<Action> Function() onActions;
  final FutureOr<void> Function(C c)? onCheck;
  final List<Rejection> rejectionList;
  final int runCount;
  final int maxCount;
  final FutureOr<void> Function()? onBefore;
  final FutureOr<void> Function()? onAfter;

  @override
  FutureOr<void> given() => onGiven?.call();
  @override
  List<Action> actions() => onActions();
  @override
  FutureOr<void> check(C c) {
    final f = onCheck;
    if (f == null) {
      c.verify(true, "");
    } else {
      return f(c);
    }
  }

  @override
  List<Rejection> rejections() => rejectionList;
  @override
  int runs() => runCount;
  @override
  int maxActions() => maxCount;
  @override
  FutureOr<void> beforeRun() => onBefore?.call();
  @override
  FutureOr<void> afterRun() => onAfter?.call();
}

/// A factory of `MadeLaw` objects with these parts. Each call gives a new object.
Law Function() made({
  required List<Action> Function() actions,
  FutureOr<void> Function()? given,
  FutureOr<void> Function(C c)? check,
  List<Rejection> rejections = const [],
  int runs = 500,
  int maxActions = 20,
  FutureOr<void> Function()? beforeRun,
  FutureOr<void> Function()? afterRun,
}) =>
    () => MadeLaw(
          onActions: actions,
          onGiven: given,
          onCheck: check,
          rejectionList: rejections,
          runCount: runs,
          maxCount: maxActions,
          onBefore: beforeRun,
          onAfter: afterRun,
        );

/// A context for `runOnce`, with the law name `made`.
Ctx newCtx(Law Function() make) =>
    Ctx(name: 'made', factory: make, maxActions: make().maxActions());
