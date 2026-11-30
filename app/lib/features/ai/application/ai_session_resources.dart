import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/data/storage/kc_ai_chat_storage.dart';

void restoreAiSessionHistory(WidgetRef ref, String accountId) {
  unawaited(
    ref
        .read(aiAssistantControllerProvider.notifier)
        .restoreHistoryForAccount(accountId),
  );
}

void clearAiSessionHistory(WidgetRef ref, String? previousUserId) {
  if (previousUserId != null && previousUserId.isNotEmpty) {
    unawaited(
      ref
          .read(kcAiChatStorageProvider)
          .clearAccount(
            envOrigin: ref.read(kcAppConfigProvider).apiBaseUrl,
            accountId: previousUserId,
          ),
    );
  }
}

void resetAiSessionResources(WidgetRef ref) {
  ref.invalidate(aiAssistantControllerProvider);
}
