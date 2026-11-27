import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';

export 'package:kantin_cerdas/features/customer/data/models/customer_models.dart'
    show
        KcOrderStatus,
        KcPaymentStatus,
        OrderItemSnapshotDto,
        OrderStatusEventDto,
        StallScheduleDto;

class OwnerStallDto {
  const OwnerStallDto({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.campus,
    required this.block,
    required this.isListed,
    required this.isOpen,
    this.description = '',
    this.waitMinutes = 0,
    this.hasPhoto = false,
  });

  factory OwnerStallDto.fromJson(Map<String, Object?> json) {
    return OwnerStallDto(
      id: _reqStr(json, 'id'),
      ownerId: _optStr(json, 'owner_id') ?? '',
      name: _reqStr(json, 'name'),
      campus: _optStr(json, 'campus') ?? '',
      block: _optStr(json, 'block') ?? '',
      description: _optStr(json, 'description') ?? '',
      waitMinutes: _optInt(json, 'wait_minutes') ?? 0,
      isListed: json['is_listed'] == true,
      isOpen: json['is_open'] == true,
      hasPhoto: json['has_photo'] == true,
    );
  }

  final String id;
  final String ownerId;
  final String name;
  final String campus;
  final String block;
  final String description;
  final int waitMinutes;
  final bool isListed;
  final bool isOpen;
  final bool hasPhoto;
}

class OwnerPublishEligibilityDto {
  const OwnerPublishEligibilityDto({
    required this.canPublish,
    required this.missingProfileFields,
    required this.availableMenuCount,
  });

  factory OwnerPublishEligibilityDto.empty() =>
      const OwnerPublishEligibilityDto(
        canPublish: false,
        missingProfileFields: ['name', 'campus', 'block'],
        availableMenuCount: 0,
      );

  factory OwnerPublishEligibilityDto.fromJson(Map<String, Object?> json) {
    final missing = (json['missing_profile_fields'] is List)
        ? (json['missing_profile_fields']! as List)
              .map((e) => e.toString())
              .toList()
        : const <String>[];
    return OwnerPublishEligibilityDto(
      canPublish: json['can_publish'] == true,
      missingProfileFields: missing,
      availableMenuCount: _optInt(json, 'available_menu_count') ?? 0,
    );
  }

  final bool canPublish;
  final List<String> missingProfileFields;
  final int availableMenuCount;
}

class OwnerStallOverviewDto {
  const OwnerStallOverviewDto({
    this.stall,
    this.schedules = const [],
    this.publishEligibility = const OwnerPublishEligibilityDto(
      canPublish: false,
      missingProfileFields: ['name', 'campus', 'block'],
      availableMenuCount: 0,
    ),
  });

  factory OwnerStallOverviewDto.fromJson(Map<String, Object?> json) {
    final stallRaw = json['stall'];
    final eligibilityRaw = json['publish_eligibility'];
    return OwnerStallOverviewDto(
      stall: stallRaw is Map
          ? OwnerStallDto.fromJson(Map<String, Object?>.from(stallRaw))
          : null,
      schedules: _optList(json, 'schedules')
          .map((e) => StallScheduleDto.fromJson(Map<String, Object?>.from(e)))
          .toList(),
      publishEligibility: eligibilityRaw is Map
          ? OwnerPublishEligibilityDto.fromJson(
              Map<String, Object?>.from(eligibilityRaw),
            )
          : OwnerPublishEligibilityDto.empty(),
    );
  }

  final OwnerStallDto? stall;
  final List<StallScheduleDto> schedules;
  final OwnerPublishEligibilityDto publishEligibility;
}

class OwnerActiveOrderCountsDto {
  const OwnerActiveOrderCountsDto({
    this.menungguKonfirmasi = 0,
    this.diproses = 0,
    this.siapDiambil = 0,
  });

  factory OwnerActiveOrderCountsDto.fromJson(Map<String, Object?> json) {
    return OwnerActiveOrderCountsDto(
      menungguKonfirmasi: _optInt(json, 'menunggu_konfirmasi') ?? 0,
      diproses: _optInt(json, 'diproses') ?? 0,
      siapDiambil: _optInt(json, 'siap_diambil') ?? 0,
    );
  }

  final int menungguKonfirmasi;
  final int diproses;
  final int siapDiambil;
}

class OwnerCategoryDto {
  const OwnerCategoryDto({
    required this.id,
    required this.stallId,
    required this.name,
    this.sortOrder = 0,
    this.activeMenuCount = 0,
    this.archivedMenuCount = 0,
    this.totalMenuCount = 0,
    this.canDelete = true,
  });

  factory OwnerCategoryDto.fromJson(Map<String, Object?> json) {
    final active = _optInt(json, 'active_menu_count') ?? 0;
    final archived = _optInt(json, 'archived_menu_count') ?? 0;
    final total = _optInt(json, 'total_menu_count') ?? (active + archived);
    return OwnerCategoryDto(
      id: _reqStr(json, 'id'),
      stallId: _optStr(json, 'stall_id') ?? '',
      name: _reqStr(json, 'name'),
      sortOrder: _optInt(json, 'sort_order') ?? 0,
      activeMenuCount: active,
      archivedMenuCount: archived,
      totalMenuCount: total,
      // OWNER-004A: hanya boleh hapus jika kosong dari menu aktif MAUPUN arsip.
      canDelete: json['can_delete'] == true && total == 0,
    );
  }

  final String id;
  final String stallId;
  final String name;
  final int sortOrder;
  final int activeMenuCount;
  final int archivedMenuCount;
  final int totalMenuCount;
  final bool canDelete;
}

class OwnerMenuDto {
  const OwnerMenuDto({
    required this.id,
    required this.stallId,
    required this.categoryId,
    required this.categoryName,
    required this.name,
    required this.price,
    required this.isAvailable,
    required this.isArchived,
    this.description = '',
    this.hasPhoto = false,
  });

  factory OwnerMenuDto.fromJson(Map<String, Object?> json) {
    return OwnerMenuDto(
      id: _reqStr(json, 'id'),
      stallId: _optStr(json, 'stall_id') ?? '',
      categoryId: _optStr(json, 'category_id') ?? '',
      categoryName: _optStr(json, 'category_name') ?? '',
      name: _reqStr(json, 'name'),
      description: _optStr(json, 'description') ?? '',
      price: _optInt(json, 'price') ?? 0,
      isAvailable: json['is_available'] == true,
      isArchived: json['is_archived'] == true,
      hasPhoto: json['has_photo'] == true,
    );
  }

  final String id;
  final String stallId;
  final String categoryId;
  final String categoryName;
  final String name;
  final String description;
  final int price;
  final bool isAvailable;
  final bool isArchived;
  final bool hasPhoto;
}

class OwnerOrderSummaryDto {
  const OwnerOrderSummaryDto({
    required this.id,
    required this.orderNumber,
    required this.stallId,
    required this.customerName,
    required this.status,
    required this.paymentStatus,
    required this.itemCount,
    required this.itemSummary,
    required this.totalAmount,
    required this.createdAt,
    this.statusReason,
    this.generalNote,
    this.prepEstimateMinutes,
  });

  factory OwnerOrderSummaryDto.fromJson(Map<String, Object?> json) {
    return OwnerOrderSummaryDto(
      id: _reqStr(json, 'id'),
      orderNumber: _reqStr(json, 'order_number'),
      stallId: _optStr(json, 'stall_id') ?? '',
      customerName: _optStr(json, 'customer_name') ?? 'Customer',
      status: KcOrderStatus.fromWireValue(_reqStr(json, 'status')),
      paymentStatus: KcPaymentStatus.fromWireValue(
        _optStr(json, 'payment_status') ?? 'belum_lunas',
      ),
      statusReason: _optStr(json, 'status_reason'),
      generalNote: _optStr(json, 'general_note'),
      itemCount: _optInt(json, 'item_count') ?? 0,
      itemSummary: _optStr(json, 'item_summary') ?? '',
      totalAmount: _optInt(json, 'total_amount') ?? 0,
      prepEstimateMinutes: _optInt(json, 'prep_estimate_minutes'),
      createdAt:
          DateTime.tryParse(_optStr(json, 'created_at') ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  final String id;
  final String orderNumber;
  final String stallId;
  final String customerName;
  final KcOrderStatus status;
  final KcPaymentStatus paymentStatus;
  final String? statusReason;
  final String? generalNote;
  final int itemCount;
  final String itemSummary;
  final int totalAmount;
  final int? prepEstimateMinutes;
  final DateTime createdAt;

  KcPaymentStatus get effectivePaymentStatus =>
      status == KcOrderStatus.selesai && paymentStatus == KcPaymentStatus.lunas
      ? KcPaymentStatus.lunas
      : KcPaymentStatus.belumLunas;
}

class OwnerOrderDetailDto {
  const OwnerOrderDetailDto({
    required this.summary,
    required this.items,
    required this.events,
  });

  factory OwnerOrderDetailDto.fromJson(Map<String, Object?> json) {
    return OwnerOrderDetailDto(
      summary: OwnerOrderSummaryDto.fromJson(json),
      items: _optList(json, 'items')
          .map(
            (e) => OrderItemSnapshotDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
      events: _optList(json, 'events')
          .map(
            (e) => OrderStatusEventDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
    );
  }

  final OwnerOrderSummaryDto summary;
  final List<OrderItemSnapshotDto> items;
  final List<OrderStatusEventDto> events;
}

class OwnerDashboardDto {
  const OwnerDashboardDto({
    this.stall,
    this.schedules = const [],
    this.publishEligibility = const OwnerPublishEligibilityDto(
      canPublish: false,
      missingProfileFields: ['name', 'campus', 'block'],
      availableMenuCount: 0,
    ),
    this.activeCounts = const OwnerActiveOrderCountsDto(),
    this.attentionOrders = const [],
  });

  factory OwnerDashboardDto.fromJson(Map<String, Object?> json) {
    final stallRaw = json['stall'];
    final eligibilityRaw = json['publish_eligibility'];
    final countsRaw = json['active_counts'];
    return OwnerDashboardDto(
      stall: stallRaw is Map
          ? OwnerStallDto.fromJson(Map<String, Object?>.from(stallRaw))
          : null,
      schedules: _optList(json, 'schedules')
          .map((e) => StallScheduleDto.fromJson(Map<String, Object?>.from(e)))
          .toList(),
      publishEligibility: eligibilityRaw is Map
          ? OwnerPublishEligibilityDto.fromJson(
              Map<String, Object?>.from(eligibilityRaw),
            )
          : OwnerPublishEligibilityDto.empty(),
      activeCounts: countsRaw is Map
          ? OwnerActiveOrderCountsDto.fromJson(
              Map<String, Object?>.from(countsRaw),
            )
          : const OwnerActiveOrderCountsDto(),
      attentionOrders: _optList(json, 'attention_orders')
          .map(
            (e) => OwnerOrderSummaryDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
    );
  }

  final OwnerStallDto? stall;
  final List<StallScheduleDto> schedules;
  final OwnerPublishEligibilityDto publishEligibility;
  final OwnerActiveOrderCountsDto activeCounts;
  final List<OwnerOrderSummaryDto> attentionOrders;
}

class OwnerOrderListDto {
  const OwnerOrderListDto({required this.items, required this.hasMore});

  factory OwnerOrderListDto.fromJson(Map<String, Object?> json) {
    return OwnerOrderListDto(
      items: _optList(json, 'items')
          .map(
            (e) => OwnerOrderSummaryDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
      hasMore: json['has_more'] == true,
    );
  }

  final List<OwnerOrderSummaryDto> items;
  final bool hasMore;
}

String _reqStr(Map<String, Object?> json, String key) {
  final value = (json[key] as String?)?.trim() ?? '';
  if (value.isEmpty) throw FormatException('Kolom wajib "$key" kosong.');
  return value;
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
