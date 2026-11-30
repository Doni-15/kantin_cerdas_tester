import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kantin_cerdas/core/session/kc_session_storage_contract.dart';
import 'package:kantin_cerdas/core/storage/kc_method_channel_session_storage.dart';

export 'package:kantin_cerdas/core/session/kc_session_clear_result.dart';
export 'package:kantin_cerdas/core/session/kc_session_storage_contract.dart';
export 'package:kantin_cerdas/core/session/kc_stored_session.dart';
export 'package:kantin_cerdas/core/storage/kc_in_memory_session_storage.dart';
export 'package:kantin_cerdas/core/storage/kc_method_channel_session_storage.dart';

final kcSessionStorageProvider = Provider<KcSessionStorage>(
  (ref) => MethodChannelKcSessionStorage(),
);
