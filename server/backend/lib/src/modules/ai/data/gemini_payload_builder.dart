import 'dart:convert';

import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider.dart';

Map<String, Object?> buildGeminiRequestPayload(AiProviderRequest request) {
  final catalogLines = [
    for (final item in request.catalogCandidates.take(16))
      {
        'id': item.id,
        'name': item.name,
        'category': item.category,
        'price_idr': item.price,
        'stall': item.stall.name,
        'stall_is_open': item.stall.isOpen,
        'owner_is_active': item.stall.ownerIsActive,
        'is_available': item.isAvailable,
        'is_orderable': item.isOrderable,
      },
  ];

  const instruction =
      'Anda asisten kuliner Kantin Cerdas (Bahasa Indonesia). '
      'Aturan wajib: '
      '1) Untuk rekomendasi katalog Kantin Cerdas, HANYA pilih ID menu yang ada pada catalog_candidates, jangan mengarang menu atau harga. '
      '2) Patuhi batas budget maksimal jika disebutkan. '
      '3) Jangan pernah menjamin keamanan alergi, kandungan bahan tersembunyi, nutrisi pasti, atau sertifikasi tanpa data terverifikasi; nyatakan ketidakpastian. '
      '4) AI read-only: tidak pernah memesan, checkout, atau mengubah keranjang. '
      '5) Keluarkan JSON murni dengan kunci: summary_text (string), recommended_menu_ids (array of UUID strings), is_general_culinary (bool), has_uncertainty_notice (bool).';

  final userContext = jsonEncode({
    'query': request.sanitizedPrompt,
    'max_budget_idr': request.maxBudget,
    'is_general_culinary_query': request.isGeneralCulinaryQuery,
    'has_allergen_or_nutrition_query': request.hasAllergenOrNutritionQuery,
    'include_unavailable_info': request.includeUnavailable,
    'catalog_candidates': catalogLines,
  });

  return {
    'systemInstruction': {
      'parts': [
        {'text': instruction},
      ],
    },
    'contents': [
      {
        'role': 'user',
        'parts': [
          {'text': userContext},
        ],
      },
    ],
    'generationConfig': {
      'temperature': 0.2,
      'maxOutputTokens': 512,
      'responseMimeType': 'application/json',
    },
  };
}
