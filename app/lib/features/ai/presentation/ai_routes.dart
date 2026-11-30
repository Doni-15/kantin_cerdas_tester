import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/features/ai/application/ai_controller.dart';
import 'package:kantin_cerdas/features/ai/presentation/pages/food_assistant_page.dart';

MaterialPageRoute<void> foodAssistantRoute({
  required ValueChanged<String> onOpenMenuDetail,
}) => MaterialPageRoute<void>(
  builder: (_) => Consumer(
    builder: (ctx, ref, _) {
      final aiState = ref.watch(aiAssistantControllerProvider);
      final aiCtrl = ref.read(aiAssistantControllerProvider.notifier);
      return FoodAssistantPage(
        aiState: aiState,
        onSendMessage: (text) => aiCtrl.sendMessage(text),
        onSearchCatalogFallback: (q) => aiCtrl.searchCatalogFallback(q),
        onOpenMenuDetail: (rec) => onOpenMenuDetail(rec.id),
        onClearHistory: () => unawaited(aiCtrl.clearHistory()),
      );
    },
  ),
);
