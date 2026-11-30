import 'package:flutter_riverpod/flutter_riverpod.dart';

class KcSessionEpoch {
  int _generation = 0;
  String? _activeAccountId;
  bool _isTerminating = false;

  int get current => _generation;
  String? get activeAccountId => _activeAccountId;
  bool get isTerminating => _isTerminating;

  int beginSession(String accountId) {
    _isTerminating = false;
    _activeAccountId = accountId;
    return ++_generation;
  }

  int beginTermination() {
    _isTerminating = true;
    _activeAccountId = null;
    return ++_generation;
  }

  void finishTermination() {
    _isTerminating = false;
  }

  int invalidate({String? nextAccountId}) {
    _isTerminating = false;
    _activeAccountId = nextAccountId;
    return ++_generation;
  }

  bool isValid(int capturedGeneration, {String? expectedAccountId}) {
    if (_isTerminating || capturedGeneration != _generation) {
      return false;
    }
    if (expectedAccountId != null && _activeAccountId != expectedAccountId) {
      return false;
    }
    return true;
  }
}

final kcSessionEpochProvider = Provider<KcSessionEpoch>(
  (ref) => KcSessionEpoch(),
);
