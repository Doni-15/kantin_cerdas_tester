import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/session/kc_session_epoch.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';

String? readAuthBearer(Ref ref) =>
    ref.read(authControllerProvider).session?.accessToken;

bool isAuthEpochActive(Ref ref, int capturedEpoch) =>
    ref.mounted && ref.read(kcSessionEpochProvider).isValid(capturedEpoch);
