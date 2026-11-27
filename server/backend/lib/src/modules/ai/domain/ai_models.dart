enum AiResponseStatus {
  catalogFallback('catalog_fallback'),
  aiResponse('ai_response'),
  aiUnavailable('ai_unavailable'),
  quotaExhausted('quota_exhausted');

  const AiResponseStatus(this.wireValue);
  final String wireValue;
}

class AiQuotaSnapshot {
  const AiQuotaSnapshot({
    required this.jakartaDate,
    required this.dailyLimit,
    required this.usedToday,
    required this.remainingToday,
    required this.projectCapConfigured,
    required this.projectQuotaKnown,
    this.projectDailyCap,
    this.projectRemainingToday,
  });

  final String jakartaDate;
  final int dailyLimit;
  final int usedToday;
  final int remainingToday;
  final bool projectCapConfigured;
  final bool projectQuotaKnown;
  final int? projectDailyCap;
  final int? projectRemainingToday;

  factory AiQuotaSnapshot.fromJson(Map<String, Object?> json) =>
      AiQuotaSnapshot(
        jakartaDate: json['jakarta_date'] as String? ?? '',
        dailyLimit: (json['daily_limit'] as num?)?.toInt() ?? 10,
        usedToday: (json['used_today'] as num?)?.toInt() ?? 0,
        remainingToday: (json['remaining_today'] as num?)?.toInt() ?? 0,
        projectCapConfigured: json['project_cap_configured'] as bool? ?? false,
        projectQuotaKnown: json['project_quota_known'] as bool? ?? false,
        projectDailyCap: (json['project_daily_cap'] as num?)?.toInt(),
        projectRemainingToday: (json['project_remaining_today'] as num?)
            ?.toInt(),
      );

  Map<String, Object?> toJson() => {
    'jakarta_date': jakartaDate,
    'daily_limit': dailyLimit,
    'used_today': usedToday,
    'remaining_today': remainingToday,
    'reset_schedule': '00:00 WIB (Asia/Jakarta)',
    'project_cap_configured': projectCapConfigured,
    'project_quota_known': projectQuotaKnown,
    if (projectQuotaKnown && projectRemainingToday != null)
      'project_remaining_today': projectRemainingToday,
  };
}

class AiStallSummary {
  const AiStallSummary({
    required this.id,
    required this.name,
    required this.block,
    required this.waitMinutes,
    required this.isOpen,
    required this.ownerIsActive,
  });

  final String id;
  final String name;
  final String block;
  final int waitMinutes;
  final bool isOpen;
  final bool ownerIsActive;

  factory AiStallSummary.fromJson(Map<String, Object?> json) => AiStallSummary(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    block: json['block'] as String? ?? '',
    waitMinutes: (json['wait_minutes'] as num?)?.toInt() ?? 0,
    isOpen: json['is_open'] as bool? ?? false,
    ownerIsActive: json['owner_is_active'] as bool? ?? false,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'block': block,
    'wait_minutes': waitMinutes,
    'is_open': isOpen,
    'owner_is_active': ownerIsActive,
  };
}

class AiMenuRecommendation {
  const AiMenuRecommendation({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.hasPhoto,
    required this.isAvailable,
    required this.isOrderable,
    required this.stall,
    this.unavailableReason,
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final int price;
  final bool hasPhoto;
  final bool isAvailable;
  final bool isOrderable;
  final String? unavailableReason;
  final AiStallSummary stall;

  factory AiMenuRecommendation.fromJson(Map<String, Object?> json) {
    final rawStall = json['stall'];
    final stallMap = rawStall is Map<String, Object?>
        ? rawStall
        : Map<String, Object?>.from(rawStall as Map);
    return AiMenuRecommendation(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      category: json['category'] as String? ?? '',
      price: (json['price'] as num?)?.toInt() ?? 0,
      hasPhoto: json['has_photo'] as bool? ?? false,
      isAvailable: json['is_available'] as bool? ?? false,
      isOrderable: json['is_orderable'] as bool? ?? false,
      unavailableReason: json['unavailable_reason'] as String?,
      stall: AiStallSummary.fromJson(stallMap),
    );
  }

  String get availabilityLabel {
    if (isOrderable) return 'Tersedia · Kantin Buka';
    return switch (unavailableReason) {
      'owner_inactive' => 'Kantin Nonaktif (Tidak Dapat Dipesan)',
      'stall_closed' => 'Kantin Tutup (Informasi)',
      'menu_unavailable' => 'Menu Habis (Informasi)',
      _ => 'Tidak Dapat Dipesan',
    };
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'category': category,
    'price': price,
    'has_photo': hasPhoto,
    'is_available': isAvailable,
    'is_orderable': isOrderable,
    'unavailable_reason': unavailableReason,
    'availability_label': availabilityLabel,
    'stall': stall.toJson(),
  };
}

class AiQuotaReservation {
  const AiQuotaReservation({
    required this.reserved,
    required this.reason,
    required this.quota,
    this.attemptId,
  });

  final bool reserved;
  final String reason;
  final String? attemptId;
  final AiQuotaSnapshot quota;

  factory AiQuotaReservation.fromJson(Map<String, Object?> json) {
    final rawQuota = json['quota'];
    final quotaMap = rawQuota is Map<String, Object?>
        ? rawQuota
        : Map<String, Object?>.from(rawQuota as Map);
    return AiQuotaReservation(
      reserved: json['reserved'] as bool? ?? false,
      reason: json['reason'] as String? ?? 'unknown',
      attemptId: json['attempt_id'] as String?,
      quota: AiQuotaSnapshot.fromJson(quotaMap),
    );
  }
}

class AiChatResult {
  const AiChatResult({
    required this.status,
    required this.reply,
    required this.recommendations,
    required this.isGeneralCulinary,
    required this.isVerifiedCatalogData,
    required this.hasUncertaintyNotice,
    required this.fallbackUsed,
    required this.fallbackReason,
    required this.quota,
    required this.providerEnabled,
    required this.providerModel,
    this.appliedMaxBudget,
  });

  final AiResponseStatus status;
  final String reply;
  final List<AiMenuRecommendation> recommendations;
  final bool isGeneralCulinary;
  final bool isVerifiedCatalogData;
  final bool hasUncertaintyNotice;
  final bool fallbackUsed;
  final String? fallbackReason;
  final AiQuotaSnapshot quota;
  final bool providerEnabled;
  final String providerModel;
  final int? appliedMaxBudget;

  Map<String, Object?> toJson() => {
    'status': status.wireValue,
    'reply': reply,
    'recommendations': [for (final item in recommendations) item.toJson()],
    'is_general_culinary': isGeneralCulinary,
    'is_verified_catalog_data': isVerifiedCatalogData,
    'has_uncertainty_notice': hasUncertaintyNotice,
    'fallback_used': fallbackUsed,
    'fallback_reason': fallbackReason,
    'applied_max_budget': appliedMaxBudget,
    'provider_enabled': providerEnabled,
    'provider_model': providerModel,
    'quota': quota.toJson(),
    'transaction_capabilities': const {
      'can_modify_cart': false,
      'can_checkout': false,
      'action': 'view_detail_only',
    },
  };
}

class AiStatusSnapshot {
  const AiStatusSnapshot({
    required this.providerEnabled,
    required this.providerReady,
    required this.model,
    required this.fallbackActive,
    required this.reasonCode,
    required this.reasonMessage,
    required this.quota,
  });

  final bool providerEnabled;
  final bool providerReady;
  final String model;
  final bool fallbackActive;
  final String reasonCode;
  final String reasonMessage;
  final AiQuotaSnapshot quota;

  Map<String, Object?> toJson() => {
    'provider_enabled': providerEnabled,
    'provider_ready': providerReady,
    'model': model,
    'fallback_active': fallbackActive,
    'reason_code': reasonCode,
    'reason_message': reasonMessage,
    'quota': quota.toJson(),
  };
}
