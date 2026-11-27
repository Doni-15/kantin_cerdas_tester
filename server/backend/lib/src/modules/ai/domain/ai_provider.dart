import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider_config.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_models.dart';

enum AiProviderErrorKind {
  disabled,
  invalidConfig,
  rateLimited,
  timeout,
  serverError,
  invalidOutput,
  networkError,
}

class AiProviderException implements Exception {
  const AiProviderException(
    this.kind,
    this.message, {
    this.uncertainOutcome = false,
  });

  final AiProviderErrorKind kind;
  final String message;
  final bool uncertainOutcome;

  @override
  String toString() => 'AiProviderException(${kind.name}: $message)';
}

class AiProviderRequest {
  const AiProviderRequest({
    required this.sanitizedPrompt,
    required this.isGeneralCulinaryQuery,
    required this.hasAllergenOrNutritionQuery,
    required this.includeUnavailable,
    required this.catalogCandidates,
    this.maxBudget,
  });

  final String sanitizedPrompt;
  final int? maxBudget;
  final bool isGeneralCulinaryQuery;
  final bool hasAllergenOrNutritionQuery;
  final bool includeUnavailable;
  final List<AiMenuRecommendation> catalogCandidates;
}

class AiProviderReply {
  const AiProviderReply({
    required this.replyText,
    required this.recommendedMenuIds,
    required this.isGeneralCulinary,
    required this.hasUncertaintyNotice,
  });

  final String replyText;
  final List<String> recommendedMenuIds;
  final bool isGeneralCulinary;
  final bool hasUncertaintyNotice;
}

abstract class AiProvider {
  String get providerId;
  String get modelName;
  AiActivationCheck checkActivation();
  bool get isReady;
  Future<AiProviderReply> generateReply(AiProviderRequest request);
}
