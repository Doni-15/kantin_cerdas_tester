import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';

/// Seluruh 9 status pesanan resmi (3 aktif + 6 terminal termasuk `Gagal Diambil`,
/// ORDER-001 s.d. ORDER-017A + amendemen ORDER-013B).
enum KcOrderStatus {
  menungguKonfirmasi('menunggu_konfirmasi', 'Menunggu Konfirmasi', true),
  diproses('diproses', 'Diproses', true),
  siapDiambil('siap_diambil', 'Siap Diambil', true),
  selesai('selesai', 'Selesai', false),
  dibatalkan('dibatalkan', 'Dibatalkan', false),
  ditolak('ditolak', 'Ditolak', false),
  gagalDipenuhi('gagal_dipenuhi', 'Gagal Dipenuhi', false),
  tidakDiambil('tidak_diambil', 'Tidak Diambil', false),
  gagalDiambil('gagal_diambil', 'Gagal Diambil', false);

  const KcOrderStatus(this.wireValue, this.label, this.isActive);

  final String wireValue;
  final String label;
  final bool isActive;

  bool get isTerminal => !isActive;

  /// Barcode Code 128 HANYA boleh ditampilkan pada status `Siap Diambil`.
  bool get showsBarcode => this == KcOrderStatus.siapDiambil;

  bool get showsReason =>
      this == KcOrderStatus.ditolak ||
      this == KcOrderStatus.gagalDipenuhi ||
      this == KcOrderStatus.gagalDiambil;

  KcStatusTone get statusTone => switch (this) {
    KcOrderStatus.menungguKonfirmasi => KcStatusTone.waiting,
    KcOrderStatus.diproses => KcStatusTone.processing,
    KcOrderStatus.siapDiambil => KcStatusTone.ready,
    KcOrderStatus.selesai => KcStatusTone.completed,
    KcOrderStatus.dibatalkan ||
    KcOrderStatus.ditolak ||
    KcOrderStatus.gagalDipenuhi ||
    KcOrderStatus.tidakDiambil ||
    KcOrderStatus.gagalDiambil => KcStatusTone.error,
  };

  static KcOrderStatus fromWireValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in KcOrderStatus.values) {
      if (value.wireValue == normalized) return value;
    }
    throw FormatException('Status pesanan tidak dikenal: $raw');
  }
}

/// Status pembayaran resmi (`Lunas` hanya untuk pesanan `Selesai`).
enum KcPaymentStatus {
  belumLunas('belum_lunas', 'Belum Lunas'),
  lunas('lunas', 'Lunas');

  const KcPaymentStatus(this.wireValue, this.label);

  final String wireValue;
  final String label;

  static KcPaymentStatus fromWireValue(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'lunas' => KcPaymentStatus.lunas,
      'belum_lunas' => KcPaymentStatus.belumLunas,
      _ => throw FormatException('Status pembayaran tidak dikenal: $raw'),
    };
  }
}

/// Status resmi pengajuan menjadi Pemilik Kantin (`ADMIN-001`, `ADMIN-002`).
enum OwnerApplicationStatus {
  pending('menunggu_review', 'Menunggu Review', KcStatusTone.waiting),
  approved('disetujui', 'Disetujui', KcStatusTone.success),
  rejected('ditolak', 'Ditolak', KcStatusTone.error);

  const OwnerApplicationStatus(this.wireValue, this.label, this.tone);

  final String wireValue;
  final String label;
  final KcStatusTone tone;

  static OwnerApplicationStatus fromWireValue(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'menunggu_review' => OwnerApplicationStatus.pending,
      'disetujui' => OwnerApplicationStatus.approved,
      'ditolak' => OwnerApplicationStatus.rejected,
      _ => throw FormatException('Status pengajuan tidak dikenal: $raw'),
    };
  }
}

class CatalogStallDto {
  const CatalogStallDto({
    required this.id,
    required this.name,
    required this.block,
    required this.isOpen,
    this.description = '',
    this.waitMinutes = 0,
    this.isListed = true,
    this.ownerActive = true,
    this.hasPhoto = false,
  });

  factory CatalogStallDto.fromJson(Map<String, Object?> json) {
    return CatalogStallDto(
      id: _reqStr(json, 'id'),
      name: _reqStr(json, 'name'),
      block: _optStr(json, 'block') ?? '',
      description: _optStr(json, 'description') ?? '',
      waitMinutes: _optInt(json, 'wait_minutes') ?? 0,
      isOpen: json['is_open'] == true,
      isListed: json['is_listed'] != false,
      ownerActive: json['owner_active'] != false,
      hasPhoto: json['has_photo'] == true,
    );
  }

  final String id;
  final String name;
  final String block;
  final String description;
  final int waitMinutes;
  final bool isOpen;
  final bool isListed;
  final bool ownerActive;
  final bool hasPhoto;

  bool get canAcceptOrders => isListed && isOpen && ownerActive;
}

class StallScheduleDto {
  const StallScheduleDto({
    required this.dayOfWeek,
    required this.isOpenDay,
    this.openTime,
    this.closeTime,
  });

  factory StallScheduleDto.fromJson(Map<String, Object?> json) {
    return StallScheduleDto(
      dayOfWeek: _optInt(json, 'day_of_week') ?? 1,
      isOpenDay: json['is_open_day'] == true,
      openTime: _optStr(json, 'open_time'),
      closeTime: _optStr(json, 'close_time'),
    );
  }

  final int dayOfWeek;
  final bool isOpenDay;
  final String? openTime;
  final String? closeTime;

  String get dayLabel => switch (dayOfWeek) {
    1 => 'Senin',
    2 => 'Selasa',
    3 => 'Rabu',
    4 => 'Kamis',
    5 => 'Jumat',
    6 => 'Sabtu',
    7 => 'Minggu',
    _ => 'Hari $dayOfWeek',
  };
}

class StallCategoryDto {
  const StallCategoryDto({
    required this.id,
    required this.name,
    this.sortOrder = 0,
  });

  factory StallCategoryDto.fromJson(Map<String, Object?> json) {
    return StallCategoryDto(
      id: _reqStr(json, 'id'),
      name: _reqStr(json, 'name'),
      sortOrder: _optInt(json, 'sort_order') ?? 0,
    );
  }

  final String id;
  final String name;
  final int sortOrder;
}

class CatalogMenuItemDto {
  const CatalogMenuItemDto({
    required this.id,
    required this.stallId,
    required this.name,
    required this.categoryName,
    required this.price,
    required this.isAvailable,
    this.categoryId,
    this.description = '',
    this.isListed = true,
    this.hasPhoto = false,
    this.stallName,
    this.block,
    this.waitMinutes = 0,
    this.stallIsOpen = true,
  });

  factory CatalogMenuItemDto.fromJson(Map<String, Object?> json) {
    return CatalogMenuItemDto(
      id: _reqStr(json, 'id'),
      stallId: _optStr(json, 'stall_id') ?? '',
      name: _reqStr(json, 'name'),
      categoryId: _optStr(json, 'category_id'),
      categoryName:
          _optStr(json, 'category_name') ?? _optStr(json, 'category') ?? '',
      description: _optStr(json, 'description') ?? '',
      price: _optInt(json, 'price') ?? 0,
      isAvailable: json['is_available'] == true,
      isListed: json['is_listed'] != false,
      hasPhoto: json['has_photo'] == true,
      stallName: _optStr(json, 'stall_name'),
      block: _optStr(json, 'block'),
      waitMinutes: _optInt(json, 'wait_minutes') ?? 0,
      stallIsOpen: json['stall_is_open'] != false,
    );
  }

  final String id;
  final String stallId;
  final String name;
  final String? categoryId;
  final String categoryName;
  final String description;
  final int price;
  final bool isAvailable;
  final bool isListed;
  final bool hasPhoto;
  final String? stallName;
  final String? block;
  final int waitMinutes;
  final bool stallIsOpen;
}

class CustomerStallDetailDto {
  const CustomerStallDetailDto({
    required this.stall,
    required this.schedules,
    required this.categories,
    required this.menus,
  });

  factory CustomerStallDetailDto.fromJson(Map<String, Object?> json) {
    final stall = CatalogStallDto.fromJson(_reqMap(json, 'stall'));
    final schedules = _optList(json, 'schedules')
        .map((e) => StallScheduleDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
    final categories = _optList(json, 'categories')
        .map((e) => StallCategoryDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
    final menus = _optList(json, 'menus')
        .map((e) => CatalogMenuItemDto.fromJson(Map<String, Object?>.from(e)))
        .where((m) => m.isListed)
        .toList();
    return CustomerStallDetailDto(
      stall: stall,
      schedules: schedules,
      categories: categories,
      menus: menus,
    );
  }

  final CatalogStallDto stall;
  final List<StallScheduleDto> schedules;
  final List<StallCategoryDto> categories;
  final List<CatalogMenuItemDto> menus;
}

class CustomerMenuDetailDto {
  const CustomerMenuDetailDto({required this.menu, required this.stall});

  factory CustomerMenuDetailDto.fromJson(Map<String, Object?> json) {
    return CustomerMenuDetailDto(
      menu: CatalogMenuItemDto.fromJson(_reqMap(json, 'menu')),
      stall: CatalogStallDto.fromJson(_reqMap(json, 'stall')),
    );
  }

  final CatalogMenuItemDto menu;
  final CatalogStallDto stall;

  bool get canOrder =>
      menu.isListed && menu.isAvailable && stall.canAcceptOrders;
}

class CustomerCartItemDto {
  const CustomerCartItemDto({
    required this.id,
    required this.menuItemId,
    required this.menuName,
    required this.categoryName,
    required this.quantity,
    required this.seenUnitPrice,
    required this.currentUnitPrice,
    required this.lineTotal,
    required this.isAvailable,
    required this.isArchived,
    required this.isListed,
    required this.priceChanged,
    this.itemNote,
    this.hasPhoto = false,
  });

  factory CustomerCartItemDto.fromJson(Map<String, Object?> json) {
    return CustomerCartItemDto(
      id: _reqStr(json, 'id'),
      menuItemId: _reqStr(json, 'menu_item_id'),
      menuName: _reqStr(json, 'menu_name'),
      categoryName: _optStr(json, 'category_name') ?? '',
      quantity: _optInt(json, 'quantity') ?? 1,
      seenUnitPrice: _optInt(json, 'seen_unit_price') ?? 0,
      currentUnitPrice: _optInt(json, 'current_unit_price') ?? 0,
      lineTotal: _optInt(json, 'line_total') ?? 0,
      itemNote: _optStr(json, 'item_note'),
      isAvailable: json['is_available'] == true,
      isArchived: json['is_archived'] == true,
      isListed: json['is_listed'] != false,
      priceChanged: json['price_changed'] == true,
      hasPhoto: json['has_photo'] == true,
    );
  }

  final String id;
  final String menuItemId;
  final String menuName;
  final String categoryName;
  final int quantity;
  final int seenUnitPrice;
  final int currentUnitPrice;
  final int lineTotal;
  final String? itemNote;
  final bool isAvailable;
  final bool isArchived;
  final bool isListed;
  final bool priceChanged;
  final bool hasPhoto;

  bool get isUnavailableOrArchived => isArchived || !isListed || !isAvailable;
}

class CustomerCartDto {
  const CustomerCartDto({
    this.stall,
    this.draftVersion = 1,
    this.generalNote,
    this.items = const [],
    this.itemCount = 0,
    this.seenSubtotal = 0,
    this.subtotal = 0,
    this.blockers = const [],
    this.canCheckout = false,
  });

  factory CustomerCartDto.empty() => const CustomerCartDto();

  factory CustomerCartDto.fromJson(Map<String, Object?> json) {
    final stallRaw = json['stall'];
    final items = _optList(json, 'items')
        .map((e) => CustomerCartItemDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
    final blockers = (json['blockers'] is List)
        ? (json['blockers']! as List).map((e) => e.toString()).toList()
        : const <String>[];

    return CustomerCartDto(
      stall: stallRaw is Map
          ? CatalogStallDto.fromJson(Map<String, Object?>.from(stallRaw))
          : null,
      draftVersion: _optInt(json, 'draft_version') ?? 1,
      generalNote: _optStr(json, 'general_note'),
      items: items,
      itemCount: _optInt(json, 'item_count') ?? items.length,
      seenSubtotal: _optInt(json, 'seen_subtotal') ?? 0,
      subtotal: _optInt(json, 'subtotal') ?? 0,
      blockers: blockers,
      canCheckout: json['can_checkout'] == true,
    );
  }

  final CatalogStallDto? stall;
  final int draftVersion;
  final String? generalNote;
  final List<CustomerCartItemDto> items;
  final int itemCount;
  final int seenSubtotal;
  final int subtotal;
  final List<String> blockers;
  final bool canCheckout;

  bool get isEmpty => items.isEmpty;

  bool get hasPriceChanges =>
      items.any((item) => item.priceChanged) ||
      blockers.contains('has_price_change');

  bool get hasItemBlockers => items.any((item) => item.isUnavailableOrArchived);

  String? get primaryBlockerMessage {
    if (isEmpty) return 'Keranjang masih kosong.';
    if (blockers.contains('owner_inactive') ||
        (stall != null && !stall!.ownerActive)) {
      return 'Kantin sementara tidak menerima pesanan.';
    }
    if (blockers.contains('stall_closed') ||
        (stall != null && !stall!.isOpen)) {
      return 'Kantin sedang tutup dan belum menerima pesanan baru.';
    }
    if (blockers.contains('stall_unlisted')) {
      return 'Kantin tidak tersedia saat ini.';
    }
    if (items.any((i) => i.isArchived || !i.isListed)) {
      return 'Hapus menu yang sudah tidak tersedia/diarsipkan untuk melanjutkan.';
    }
    if (items.any((i) => !i.isAvailable)) {
      return 'Hapus menu yang sedang habis untuk melanjutkan.';
    }
    if (hasPriceChanges) {
      return 'Harga menu berubah. Setujui harga terbaru sebelum checkout.';
    }
    if (!canCheckout && blockers.isNotEmpty) {
      return 'Periksa kembali item keranjang sebelum checkout.';
    }
    return null;
  }
}

class CheckoutAttemptDto {
  const CheckoutAttemptDto({
    required this.attemptId,
    required this.cartVersion,
    required this.payloadHash,
  });

  factory CheckoutAttemptDto.fromJson(Map<String, Object?> json) {
    return CheckoutAttemptDto(
      attemptId: _reqStr(json, 'attempt_id'),
      cartVersion: _optInt(json, 'cart_version') ?? 1,
      payloadHash: _optStr(json, 'payload_hash') ?? '',
    );
  }

  final String attemptId;
  final int cartVersion;
  final String payloadHash;
}

class CheckoutAttemptLookupDto {
  const CheckoutAttemptLookupDto({
    required this.attemptId,
    required this.status,
    this.order,
  });

  factory CheckoutAttemptLookupDto.fromJson(Map<String, Object?> json) {
    final orderRaw = json['order'];
    return CheckoutAttemptLookupDto(
      attemptId: _reqStr(json, 'attempt_id'),
      status: _optStr(json, 'status') ?? 'pending',
      order: orderRaw is Map
          ? CustomerOrderDetailDto.fromJson(Map<String, Object?>.from(orderRaw))
          : null,
    );
  }

  final String attemptId;
  final String status;
  final CustomerOrderDetailDto? order;

  bool get isCommitted => status == 'committed' && order != null;
}

class CheckoutResultDto {
  const CheckoutResultDto({required this.replayed, required this.order});

  factory CheckoutResultDto.fromJson(Map<String, Object?> json) {
    return CheckoutResultDto(
      replayed: json['replayed'] == true,
      order: CustomerOrderDetailDto.fromJson(_reqMap(json, 'order')),
    );
  }

  final bool replayed;
  final CustomerOrderDetailDto order;
}

class OrderItemSnapshotDto {
  const OrderItemSnapshotDto({
    required this.menuItemId,
    required this.menuName,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
    this.itemNote,
  });

  factory OrderItemSnapshotDto.fromJson(Map<String, Object?> json) {
    return OrderItemSnapshotDto(
      menuItemId: _optStr(json, 'menu_item_id') ?? '',
      menuName: _reqStr(json, 'menu_name'),
      quantity: _optInt(json, 'quantity') ?? 1,
      unitPrice: _optInt(json, 'unit_price') ?? 0,
      lineTotal: _optInt(json, 'line_total') ?? 0,
      itemNote: _optStr(json, 'item_note'),
    );
  }

  final String menuItemId;
  final String menuName;
  final int quantity;
  final int unitPrice;
  final int lineTotal;
  final String? itemNote;
}

class OrderStatusEventDto {
  const OrderStatusEventDto({
    required this.id,
    required this.toStatus,
    required this.actorRole,
    required this.createdAt,
    this.fromStatus,
    this.reason,
  });

  factory OrderStatusEventDto.fromJson(Map<String, Object?> json) {
    final fromRaw = _optStr(json, 'from_status');
    return OrderStatusEventDto(
      id: _optStr(json, 'id') ?? '',
      fromStatus: fromRaw == null ? null : KcOrderStatus.fromWireValue(fromRaw),
      toStatus: KcOrderStatus.fromWireValue(_reqStr(json, 'to_status')),
      actorRole: _optStr(json, 'actor_role') ?? '',
      reason: _optStr(json, 'reason'),
      createdAt:
          DateTime.parse(_reqStr(json, 'created_at')).toUtc(),
    );
  }

  final String id;
  final KcOrderStatus? fromStatus;
  final KcOrderStatus toStatus;
  final String actorRole;
  final String? reason;
  final DateTime createdAt;
}

class CustomerOrderSummaryDto {
  const CustomerOrderSummaryDto({
    required this.id,
    required this.orderNumber,
    required this.stallId,
    required this.stallName,
    required this.stallBlock,
    required this.customerName,
    required this.status,
    required this.paymentStatus,
    required this.itemCount,
    required this.itemSummary,
    required this.totalAmount,
    required this.createdAt,
    this.stallCampus,
    this.statusReason,
    this.generalNote,
    this.prepEstimateMinutes,
    this.updatedAt,
    this.acceptedAt,
    this.readyAt,
    this.terminalAt,
  });

  factory CustomerOrderSummaryDto.fromJson(Map<String, Object?> json) {
    return CustomerOrderSummaryDto(
      id: _reqStr(json, 'id'),
      orderNumber: _reqStr(json, 'order_number'),
      stallId: _optStr(json, 'stall_id') ?? '',
      stallName: _optStr(json, 'stall_name') ?? '',
      stallBlock: _optStr(json, 'stall_block') ?? '',
      stallCampus: _optStr(json, 'stall_campus'),
      customerName: _optStr(json, 'customer_name') ?? '',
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
          DateTime.parse(_reqStr(json, 'created_at')).toUtc(),
      updatedAt: _optDate(json, 'updated_at'),
      acceptedAt: _optDate(json, 'accepted_at'),
      readyAt: _optDate(json, 'ready_at'),
      terminalAt: _optDate(json, 'terminal_at'),
    );
  }

  final String id;
  final String orderNumber;
  final String stallId;
  final String stallName;
  final String stallBlock;
  final String? stallCampus;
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
  final DateTime? updatedAt;
  final DateTime? acceptedAt;
  final DateTime? readyAt;
  final DateTime? terminalAt;

  /// Aturan bisnis: `Lunas` HANYA untuk status `Selesai`.
  KcPaymentStatus get effectivePaymentStatus =>
      status == KcOrderStatus.selesai && paymentStatus == KcPaymentStatus.lunas
      ? KcPaymentStatus.lunas
      : KcPaymentStatus.belumLunas;

  bool get canCustomerCancel => status == KcOrderStatus.menungguKonfirmasi;
}

class CustomerOrderDetailDto {
  const CustomerOrderDetailDto({
    required this.summary,
    required this.items,
    required this.events,
  });

  factory CustomerOrderDetailDto.fromJson(Map<String, Object?> json) {
    final summary = CustomerOrderSummaryDto.fromJson(json);
    final items = _optList(json, 'items')
        .map((e) => OrderItemSnapshotDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
    final events = _optList(json, 'events')
        .map((e) => OrderStatusEventDto.fromJson(Map<String, Object?>.from(e)))
        .toList();
    return CustomerOrderDetailDto(
      summary: summary,
      items: items,
      events: events,
    );
  }

  final CustomerOrderSummaryDto summary;
  final List<OrderItemSnapshotDto> items;
  final List<OrderStatusEventDto> events;
}

class CustomerOrderListDto {
  const CustomerOrderListDto({required this.items, required this.hasMore});

  factory CustomerOrderListDto.fromJson(Map<String, Object?> json) {
    final items = _optList(json, 'items')
        .map(
          (e) => CustomerOrderSummaryDto.fromJson(Map<String, Object?>.from(e)),
        )
        .toList();
    return CustomerOrderListDto(
      items: items,
      hasMore: json['has_more'] == true,
    );
  }

  final List<CustomerOrderSummaryDto> items;
  final bool hasMore;
}

class OwnerApplicationDto {
  const OwnerApplicationDto({
    required this.id,
    required this.plannedStallName,
    required this.plannedLocation,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.rejectionReason,
    this.decidedAt,
  });

  factory OwnerApplicationDto.fromJson(Map<String, Object?> json) {
    return OwnerApplicationDto(
      id: _reqStr(json, 'id'),
      plannedStallName: _optStr(json, 'planned_stall_name') ?? '',
      plannedLocation: _optStr(json, 'planned_location') ?? '',
      reason: _optStr(json, 'reason') ?? '',
      status: OwnerApplicationStatus.fromWireValue(_reqStr(json, 'status')),
      rejectionReason: _optStr(json, 'rejection_reason'),
      createdAt:
          DateTime.parse(_reqStr(json, 'created_at')).toUtc(),
      decidedAt: _optDate(json, 'decided_at'),
    );
  }

  final String id;
  final String plannedStallName;
  final String plannedLocation;
  final String reason;
  final OwnerApplicationStatus status;
  final String? rejectionReason;
  final DateTime createdAt;
  final DateTime? decidedAt;
}

class OwnerApplicationStateDto {
  const OwnerApplicationStateDto({
    required this.activeOrderIndicator,
    this.latestApplication,
  });

  factory OwnerApplicationStateDto.fromJson(Map<String, Object?> json) {
    final latestRaw = json['latest_application'];
    return OwnerApplicationStateDto(
      activeOrderIndicator: _reqMap(json, 'active_order_indicator')['has_active_orders'] == true,
      latestApplication: latestRaw is Map
          ? OwnerApplicationDto.fromJson(Map<String, Object?>.from(latestRaw))
          : null,
    );
  }

  final bool activeOrderIndicator;
  final OwnerApplicationDto? latestApplication;
}

class CatalogPageDto<T> {
  const CatalogPageDto({required this.items, this.nextCursor});

  final List<T> items;
  final String? nextCursor;
}

String _reqStr(Map<String, Object?> json, String key) {
  final value = (json[key] as String?)?.trim() ?? '';
  if (value.isEmpty) {
    throw FormatException('Kolom wajib "$key" kosong.');
  }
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

DateTime? _optDate(Map<String, Object?> json, String key) {
  final raw = _optStr(json, key);
  return raw == null ? null : DateTime.tryParse(raw)?.toUtc();
}

Map<String, Object?> _reqMap(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is Map) return Map<String, Object?>.from(raw);
  throw FormatException('Objek wajib "$key" tidak valid.');
}

List<Map<dynamic, dynamic>> _optList(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is! List) return const [];
  return raw.whereType<Map<dynamic, dynamic>>().toList();
}
