import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';

class AuthMutationGuard {
  Object? _mutation;

  bool get mutationInFlight => _mutation != null;

  Object begin() {
    return _mutation = Object();
  }

  bool owns(Object operation) {
    return identical(_mutation, operation);
  }

  bool isCurrent(
    Object operation,
    Ref ref,
    KcSessionEpoch epoch,
    int generation,
  ) =>
      owns(operation) &&
      ref.mounted &&
      identical(ref.read(kcSessionEpochProvider), epoch) &&
      epoch.isValid(generation);

  void release(Object operation) {
    if (owns(operation)) clear();
  }

  void clear() {
    _mutation = null;
  }
}
