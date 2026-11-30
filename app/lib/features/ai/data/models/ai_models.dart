/// Status respons dari endpoint `POST /v1/ai/chat`.
enum AiResponseStatus {
  catalogFallback('catalog_fallback'),
  aiResponse('ai_response'),
  aiUnavailable('ai_unavailable'),
  quotaExhausted('quota_exhausted');

  const AiResponseStatus(this.wireValue);

  final String wireValue;

  bool get isFallbackOrUnavailable => this != AiResponseStatus.aiResponse;

  static AiResponseStatus fromWireValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in AiResponseStatus.values) {
      if (value.wireValue == normalized) return value;
    }
    return AiResponseStatus.catalogFallback;
  }
}

/// Snapshot kuota AI harian terverifikasi dari backend (reset 00:00 Asia/Jakarta).
class AiQuotaSnapshotDto {
  const AiQuotaSnapshotDto({
    required this.jakartaDate,
    required this.dailyLimit,
    required this.usedToday,
    required this.remainingToday,
    required this.resetSchedule,
    required this.projectCapConfigured,
    required this.projectQuotaKnown,
    this.projectRemainingToday,
  });

  factory AiQuotaSnapshotDto.fromJson(Map<String, Object?> json) {
    return AiQuotaSnapshotDto(
      jakartaDate: _optStr(json, 'jakarta_date') ?? '',
      dailyLimit: _optInt(json, 'daily_limit') ?? 10,
      usedToday: _optInt(json, 'used_today') ?? 0,
      remainingToday: _optInt(json, 'remaining_today') ?? 0,
      resetSchedule:
          _optStr(json, 'reset_schedule') ?? '00:00 WIB (Asia/Jakarta)',
      projectCapConfigured: json['project_cap_configured'] == true,
      projectQuotaKnown: json['project_quota_known'] == true,
      projectRemainingToday: _optInt(json, 'project_remaining_today'),
    );
  }

  /// Mengembalikan `null` jika payload kuota tidak lengkap agar UI tidak pernah
  /// memalsukan angka `0/10` atau status `isExhausted`.
  static AiQuotaSnapshotDto? tryFromJson(Map<String, Object?> json) {
    final dailyLimit = _optInt(json, 'daily_limit');
    final remainingToday = _optInt(json, 'remaining_today');
    if (dailyLimit == null || remainingToday == null) return null;
    return AiQuotaSnapshotDto.fromJson(json);
  }

  final String jakartaDate;
  final int dailyLimit;
  final int usedToday;
  final int remainingToday;
  final String resetSchedule;
  final bool projectCapConfigured;
  final bool projectQuotaKnown;
  final int? projectRemainingToday;

  bool get isExhausted => remainingToday <= 0;
}

/// Ringkasan kantin pada kartu rekomendasi katalog nyata.
class AiStallSummaryDto {
  const AiStallSummaryDto({
    required this.id,
    required this.name,
    required this.block,
    required this.waitMinutes,
    required this.isOpen,
    required this.ownerIsActive,
  });

  factory AiStallSummaryDto.fromJson(Map<String, Object?> json) {
    return AiStallSummaryDto(
      id: _optStr(json, 'id') ?? '',
      name: _optStr(json, 'name') ?? 'Kantin',
      block: _optStr(json, 'block') ?? '',
      waitMinutes: _optInt(json, 'wait_minutes') ?? 0,
      isOpen: json['is_open'] == true,
      ownerIsActive: json['owner_is_active'] != false,
    );
  }

  final String id;
  final String name;
  final String block;
  final int waitMinutes;
  final bool isOpen;
  final bool ownerIsActive;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'block': block,
    'wait_minutes': waitMinutes,
    'is_open': isOpen,
    'owner_is_active': ownerIsActive,
  };
}

/// Kartu rekomendasi menu dari katalog nyata backend (`AI-002`, `AI-005`).
/// Aksi tunggal yang diizinkan: `Lihat Detail` (read-only).
class AiMenuRecommendationDto {
  const AiMenuRecommendationDto({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.hasPhoto,
    required this.isAvailable,
    required this.isOrderable,
    required this.availabilityLabel,
    required this.stall,
    this.unavailableReason,
  });

  factory AiMenuRecommendationDto.fromJson(Map<String, Object?> json) {
    final rawStall = json['stall'];
    final stall = rawStall is Map
        ? AiStallSummaryDto.fromJson(Map<String, Object?>.from(rawStall))
        : const AiStallSummaryDto(
            id: '',
            name: 'Kantin',
            block: '',
            waitMinutes: 0,
            isOpen: false,
            ownerIsActive: false,
          );
    final isOrderable = json['is_orderable'] == true;
    final unavailableReason = _optStr(json, 'unavailable_reason');
    final fallbackLabel = isOrderable
        ? 'Tersedia · Kantin Buka'
        : switch (unavailableReason) {
            'owner_inactive' => 'Kantin Nonaktif (Tidak Dapat Dipesan)',
            'stall_closed' => 'Kantin Tutup (Informasi)',
            'menu_unavailable' => 'Menu Habis (Informasi)',
            _ => 'Tidak Dapat Dipesan',
          };

    return AiMenuRecommendationDto(
      id: _optStr(json, 'id') ?? '',
      name: _optStr(json, 'name') ?? 'Menu',
      description: _optStr(json, 'description') ?? '',
      category: _optStr(json, 'category') ?? '',
      price: _optInt(json, 'price') ?? 0,
      hasPhoto: json['has_photo'] == true,
      isAvailable: json['is_available'] == true,
      isOrderable: isOrderable,
      unavailableReason: unavailableReason,
      availabilityLabel: _optStr(json, 'availability_label') ?? fallbackLabel,
      stall: stall,
    );
  }

  final String id;
  final String name;
  final String description;
  final String category;
  final int price;
  final bool hasPhoto;
  final bool isAvailable;
  final bool isOrderable;
  final String? unavailableReason;
  final String availabilityLabel;
  final AiStallSummaryDto stall;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'description': description,
    'category': category,
    'price': price,
    'has_photo': hasPhoto,
    'is_available': isAvailable,
    'is_orderable': isOrderable,
    'unavailable_reason': ?unavailableReason,
    'availability_label': availabilityLabel,
    'stall': stall.toJson(),
  };
}

/// Respons endpoint `POST /v1/ai/chat`.
class AiChatResultDto {
  const AiChatResultDto({
    required this.status,
    required this.reply,
    required this.recommendations,
    required this.isGeneralCulinary,
    required this.isVerifiedCatalogData,
    required this.hasUncertaintyNotice,
    required this.fallbackUsed,
    required this.quota,
    required this.providerEnabled,
    required this.providerModel,
    this.fallbackReason,
    this.appliedMaxBudget,
  });

  factory AiChatResultDto.fromJson(Map<String, Object?> json) {
    final quotaRaw = json['quota'];
    return AiChatResultDto(
      status: AiResponseStatus.fromWireValue(
        _optStr(json, 'status') ?? 'catalog_fallback',
      ),
      reply: _optStr(json, 'reply') ?? '',
      recommendations: _optList(json, 'recommendations')
          .map(
            (e) =>
                AiMenuRecommendationDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
      isGeneralCulinary: json['is_general_culinary'] == true,
      isVerifiedCatalogData: json['is_verified_catalog_data'] == true,
      hasUncertaintyNotice: json['has_uncertainty_notice'] == true,
      fallbackUsed: json['fallback_used'] == true,
      fallbackReason: _optStr(json, 'fallback_reason'),
      appliedMaxBudget: _optInt(json, 'applied_max_budget'),
      providerEnabled: json['provider_enabled'] == true,
      providerModel: _optStr(json, 'provider_model') ?? '',
      quota: quotaRaw is Map
          ? AiQuotaSnapshotDto.tryFromJson(Map<String, Object?>.from(quotaRaw))
          : null,
    );
  }

  final AiResponseStatus status;
  final String reply;
  final List<AiMenuRecommendationDto> recommendations;
  final bool isGeneralCulinary;
  final bool isVerifiedCatalogData;
  final bool hasUncertaintyNotice;
  final bool fallbackUsed;
  final String? fallbackReason;
  final int? appliedMaxBudget;
  final bool providerEnabled;
  final String providerModel;
  final AiQuotaSnapshotDto? quota;
}

/// Respons endpoint `GET /v1/ai/status`.
class AiStatusSnapshotDto {
  const AiStatusSnapshotDto({
    required this.providerEnabled,
    required this.providerReady,
    required this.model,
    required this.fallbackActive,
    required this.reasonCode,
    required this.reasonMessage,
    this.quota,
  });

  factory AiStatusSnapshotDto.fromJson(Map<String, Object?> json) {
    final quotaRaw = json['quota'];
    return AiStatusSnapshotDto(
      providerEnabled: json['provider_enabled'] == true,
      providerReady: json['provider_ready'] == true,
      model: _optStr(json, 'model') ?? '',
      fallbackActive: json['fallback_active'] == true,
      reasonCode: _optStr(json, 'reason_code') ?? '',
      reasonMessage: _optStr(json, 'reason_message') ?? '',
      quota: quotaRaw is Map
          ? AiQuotaSnapshotDto.tryFromJson(Map<String, Object?>.from(quotaRaw))
          : null,
    );
  }

  final bool providerEnabled;
  final bool providerReady;
  final String model;
  final bool fallbackActive;
  final String reasonCode;
  final String reasonMessage;
  final AiQuotaSnapshotDto? quota;
}

/// Respons endpoint `GET /v1/ai/recommendations` (mode Catalog Fallback, 0 kuota AI).
class AiCatalogRecommendationsDto {
  const AiCatalogRecommendationsDto({required this.items, this.quota});

  factory AiCatalogRecommendationsDto.fromJson(Map<String, Object?> json) {
    final quotaRaw = json['quota'];
    return AiCatalogRecommendationsDto(
      items: _optList(json, 'items')
          .map(
            (e) =>
                AiMenuRecommendationDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
      quota: quotaRaw is Map
          ? AiQuotaSnapshotDto.tryFromJson(Map<String, Object?>.from(quotaRaw))
          : null,
    );
  }

  final List<AiMenuRecommendationDto> items;
  final AiQuotaSnapshotDto? quota;
}

String? _optStr(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _optInt(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw);
  return null;
}

List<Map<dynamic, dynamic>> _optList(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is! List) return const [];
  return raw.whereType<Map<dynamic, dynamic>>().toList();
}
