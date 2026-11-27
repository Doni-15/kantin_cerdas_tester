import 'package:kantin_cerdas_backend/src/modules/ai/application/ai_input_guard.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_models.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_provider_config.dart';

AiChatResult buildAiFallbackResponse({
  required AiProviderConfig config,
  required AiInputAnalysis analysis,
  required List<AiMenuRecommendation> catalogMatches,
  required AiQuotaSnapshot quota,
  required AiResponseStatus status,
  required String fallbackReason,
}) {
  final baseText = _buildCatalogFallbackCopy(
    analysis: analysis,
    catalogMatches: catalogMatches,
    status: status,
    fallbackReason: fallbackReason,
  );
  final safeText = AiInputGuard.enforceFoodSafetyOutput(
    baseText,
    requireUncertainty: analysis.isAllergenOrNutritionQuery,
  );

  return AiChatResult(
    status: status,
    reply: safeText.text,
    recommendations: catalogMatches,
    isGeneralCulinary: false,
    isVerifiedCatalogData: true,
    hasUncertaintyNotice: safeText.addedNotice,
    fallbackUsed: true,
    fallbackReason: fallbackReason,
    quota: quota,
    providerEnabled: config.enabled,
    providerModel: config.model,
    appliedMaxBudget: analysis.maxBudget,
  );
}

({String text, bool addedNotice}) buildAiReadOnlyOrderReply(
  List<AiMenuRecommendation> matches, {
  required int? maxBudget,
  required bool requireUncertainty,
}) {
  final buffer = StringBuffer(
    'Food Assistant bersifat read-only sehingga tidak dapat menambahkan item ke keranjang atau melakukan checkout otomatis. ',
  );
  if (matches.isNotEmpty) {
    buffer.write(
      'Silakan ketuk tombol "Lihat Detail" pada kartu menu di bawah untuk memilih porsi, catatan, lalu memasukkan ke keranjang secara manual.',
    );
  } else if (maxBudget != null) {
    buffer.write(
      'Tidak ada menu yang dapat dipesan dengan budget maksimal Rp$maxBudget saat ini.',
    );
  } else {
    buffer.write(
      'Silakan buka menu melalui kartu rekomendasi atau tab Cari, lalu ketuk "Lihat Detail" untuk memesan.',
    );
  }
  return AiInputGuard.enforceFoodSafetyOutput(
    buffer.toString(),
    requireUncertainty: requireUncertainty,
  );
}

String _buildCatalogFallbackCopy({
  required AiInputAnalysis analysis,
  required List<AiMenuRecommendation> catalogMatches,
  required AiResponseStatus status,
  required String fallbackReason,
}) {
  final header = switch (status) {
    AiResponseStatus.quotaExhausted =>
      'Kuota harian AI Anda (maksimal ${AiProviderConfig.maxCustomerDailyLimit} panggilan/hari WIB) telah tercapai dan akan direset pukul 00:00 WIB.',
    AiResponseStatus.aiUnavailable when analysis.isGeneralCulinaryQuery =>
      'Percakapan kuliner umum atau resep AI belum tersedia saat ini ($fallbackReason). Sebagai gantinya, Anda tetap dapat menelusuri menu katalog Kantin Cerdas.',
    AiResponseStatus.aiUnavailable =>
      'Layanan AI eksternal sedang tidak tersedia ($fallbackReason), sehingga Food Assistant menampilkan hasil pencarian katalog nyata secara langsung.',
    _ =>
      'Asisten AI eksternal belum diaktifkan; hasil berikut diambil langsung dari pencarian katalog Kantin Cerdas yang terverifikasi.',
  };

  if (catalogMatches.isEmpty) {
    if (analysis.maxBudget != null) {
      return '$header\n\nBelum ditemukan menu yang sesuai kriteria dengan budget maksimal Rp${analysis.maxBudget}.';
    }
    if (analysis.isGeneralCulinaryQuery) {
      return header;
    }
    return '$header\n\nTidak ada menu aktif yang cocok dengan pencarian Anda saat ini. Coba kata kunci lain atau buka tab Cari.';
  }

  final orderableCount = catalogMatches.where((e) => e.isOrderable).length;
  final infoCount = catalogMatches.length - orderableCount;
  final summary = StringBuffer(
    '$header\n\nDitemukan ${catalogMatches.length} menu dari katalog nyata',
  );
  if (analysis.maxBudget != null) {
    summary.write(' dengan budget maksimal Rp${analysis.maxBudget}');
  }
  if (infoCount > 0) {
    summary.write(
      ' ($orderableCount siap dipesan, $infoCount berstatus tidak tersedia/kantin tutup hanya sebagai informasi).',
    );
  } else {
    summary.write(' yang siap dipesan. Ketuk "Lihat Detail" untuk memesan.');
  }
  return summary.toString();
}
