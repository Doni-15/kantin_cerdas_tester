import 'package:kantin_cerdas/features/auth/data/models/auth_models.dart';
import 'package:kantin_cerdas/features/customer/data/models/customer_models.dart';
import 'package:kantin_cerdas/shared/widgets/kc_status_text.dart';

export 'package:kantin_cerdas/features/auth/data/models/auth_models.dart'
    show KcAccountRole;
export 'package:kantin_cerdas/features/customer/data/models/customer_models.dart'
    show StallScheduleDto;

/// Status resmi pengajuan menjadi Pemilik Kantin sesuai kontrak SQL/Shelf
/// (`menunggu_review`, `disetujui`, `ditolak`).
enum AdminApplicationStatus {
  menungguReview('menunggu_review', 'Menunggu Review', KcStatusTone.waiting),
  disetujui('disetujui', 'Disetujui', KcStatusTone.success),
  ditolak('ditolak', 'Ditolak', KcStatusTone.error);

  const AdminApplicationStatus(this.wireValue, this.label, this.tone);

  final String wireValue;
  final String label;
  final KcStatusTone tone;

  bool get isPending => this == AdminApplicationStatus.menungguReview;

  static AdminApplicationStatus fromWireValue(String raw) {
    final normalized = raw.trim().toLowerCase();
    for (final value in AdminApplicationStatus.values) {
      if (value.wireValue == normalized) return value;
    }
    throw FormatException('Status pengajuan Owner tidak dikenal: $raw');
  }
}

/// Indikator pesanan aktif read-only dari backend (`CUSTOMER-006A`, `ADMIN-002`,
/// `ADMIN-003A`). Hanya boolean/agregat tanpa rincian isi pesanan atau transaksi.
class ActiveOrderIndicatorDto {
  const ActiveOrderIndicatorDto({
    required this.userId,
    required this.hasActiveOrders,
    required this.activeOrderCount,
  });

  factory ActiveOrderIndicatorDto.empty([String userId = '']) =>
      ActiveOrderIndicatorDto(
        userId: userId,
        hasActiveOrders: false,
        activeOrderCount: 0,
      );

  factory ActiveOrderIndicatorDto.fromJson(Map<String, Object?> json) {
    final count = _optInt(json, 'active_order_count') ?? 0;
    return ActiveOrderIndicatorDto(
      userId: _optStr(json, 'user_id') ?? '',
      hasActiveOrders: json['has_active_orders'] == true || count > 0,
      activeOrderCount: count,
    );
  }

  final String userId;
  final bool hasActiveOrders;
  final int activeOrderCount;

  String get displayLabel => hasActiveOrders ? 'Ada' : 'Tidak Ada';
}

/// Ringkasan pengajuan terbaru di Beranda Admin (`kc_admin_dashboard`).
class AdminPendingPreviewDto {
  const AdminPendingPreviewDto({
    required this.id,
    required this.customerId,
    required this.applicantName,
    required this.applicantEmail,
    required this.plannedStallName,
    required this.plannedLocation,
    required this.status,
    required this.createdAt,
  });

  factory AdminPendingPreviewDto.fromJson(Map<String, Object?> json) {
    return AdminPendingPreviewDto(
      id: _reqStr(json, 'id'),
      customerId: _optStr(json, 'customer_id') ?? '',
      applicantName: _optStr(json, 'applicant_name') ?? 'Pengguna',
      applicantEmail: _optStr(json, 'applicant_email') ?? '',
      plannedStallName: _optStr(json, 'planned_stall_name') ?? '',
      plannedLocation: _optStr(json, 'planned_location') ?? '',
      status: AdminApplicationStatus.fromWireValue(
        _optStr(json, 'status') ?? 'menunggu_review',
      ),
      createdAt: _optDate(json, 'created_at') ?? _epochUtc,
    );
  }

  final String id;
  final String customerId;
  final String applicantName;
  final String applicantEmail;
  final String plannedStallName;
  final String plannedLocation;
  final AdminApplicationStatus status;
  final DateTime createdAt;
}

/// Ringkasan administratif Beranda Admin (`ADMIN-005`, `UI-ADMIN-001`).
/// Tanpa total transaksi, pendapatan, atau rincian pesanan.
class AdminDashboardSummaryDto {
  const AdminDashboardSummaryDto({
    required this.totalUsers,
    required this.activeUsers,
    required this.inactiveUsers,
    required this.pendingApplications,
    required this.totalStalls,
    required this.publishedStalls,
    required this.openStalls,
    this.recentPendingApplications = const [],
  });

  factory AdminDashboardSummaryDto.fromJson(Map<String, Object?> json) {
    return AdminDashboardSummaryDto(
      totalUsers: _optInt(json, 'total_users') ?? 0,
      activeUsers: _optInt(json, 'active_users') ?? 0,
      inactiveUsers: _optInt(json, 'inactive_users') ?? 0,
      pendingApplications: _optInt(json, 'pending_applications') ?? 0,
      totalStalls: _optInt(json, 'total_stalls') ?? 0,
      publishedStalls: _optInt(json, 'published_stalls') ?? 0,
      openStalls: _optInt(json, 'open_stalls') ?? 0,
      recentPendingApplications: _optList(json, 'recent_pending_applications')
          .map(
            (e) =>
                AdminPendingPreviewDto.fromJson(Map<String, Object?>.from(e)),
          )
          .toList(),
    );
  }

  final int totalUsers;
  final int activeUsers;
  final int inactiveUsers;
  final int pendingApplications;
  final int totalStalls;
  final int publishedStalls;
  final int openStalls;
  final List<AdminPendingPreviewDto> recentPendingApplications;
}

/// Detail/item pengajuan menjadi Pemilik Kantin (`UI-ADMIN-002`).
class AdminApplicationDto {
  const AdminApplicationDto({
    required this.id,
    required this.customerId,
    required this.applicantName,
    required this.applicantEmail,
    required this.applicantRole,
    required this.applicantIsActive,
    required this.plannedStallName,
    required this.plannedLocation,
    required this.reason,
    required this.status,
    required this.createdAt,
    required this.activeOrderIndicator,
    this.rejectionReason,
    this.decidedBy,
    this.decidedByName,
    this.decidedAt,
  });

  factory AdminApplicationDto.fromJson(Map<String, Object?> json) {
    final indicatorRaw = json['active_order_indicator'];
    final customerId = _optStr(json, 'customer_id') ?? '';
    return AdminApplicationDto(
      id: _reqStr(json, 'id'),
      customerId: customerId,
      applicantName: _optStr(json, 'applicant_name') ?? 'Pengguna',
      applicantEmail: _optStr(json, 'applicant_email') ?? '',
      applicantRole: KcAccountRole.fromWireValue(
        _optStr(json, 'applicant_role') ?? 'customer',
      ),
      applicantIsActive: json['applicant_is_active'] != false,
      plannedStallName: _optStr(json, 'planned_stall_name') ?? '',
      plannedLocation: _optStr(json, 'planned_location') ?? '',
      reason: _optStr(json, 'reason') ?? '',
      status: AdminApplicationStatus.fromWireValue(
        _optStr(json, 'status') ?? 'menunggu_review',
      ),
      rejectionReason: _optStr(json, 'rejection_reason'),
      decidedBy: _optStr(json, 'decided_by'),
      decidedByName: _optStr(json, 'decided_by_name'),
      decidedAt: _optDate(json, 'decided_at'),
      createdAt: _optDate(json, 'created_at') ?? _epochUtc,
      activeOrderIndicator: indicatorRaw is Map
          ? ActiveOrderIndicatorDto.fromJson(
              Map<String, Object?>.from(indicatorRaw),
            )
          : ActiveOrderIndicatorDto.empty(customerId),
    );
  }

  final String id;
  final String customerId;
  final String applicantName;
  final String applicantEmail;
  final KcAccountRole applicantRole;
  final bool applicantIsActive;
  final String plannedStallName;
  final String plannedLocation;
  final String reason;
  final AdminApplicationStatus status;
  final String? rejectionReason;
  final String? decidedBy;
  final String? decidedByName;
  final DateTime? decidedAt;
  final DateTime createdAt;
  final ActiveOrderIndicatorDto activeOrderIndicator;

  /// Persetujuan diblokir jika masih ada pesanan aktif (`CUSTOMER-006A`, `ADMIN-002`).
  bool get canApprove =>
      status.isPending &&
      applicantIsActive &&
      !activeOrderIndicator.hasActiveOrders;
}

/// Catatan audit immutable tindakan administratif (`admin_action_logs`).
class AdminActionLogDto {
  const AdminActionLogDto({
    required this.id,
    required this.adminId,
    required this.adminName,
    required this.actionType,
    required this.targetUserId,
    required this.summary,
    required this.createdAt,
    this.targetUserName,
    this.targetApplicationId,
    this.reason,
  });

  factory AdminActionLogDto.fromJson(Map<String, Object?> json) {
    return AdminActionLogDto(
      id: _reqStr(json, 'id'),
      adminId: _optStr(json, 'admin_id') ?? '',
      adminName: _optStr(json, 'admin_name') ?? 'Admin',
      actionType: _optStr(json, 'action_type') ?? '',
      targetUserId: _optStr(json, 'target_user_id') ?? '',
      targetUserName: _optStr(json, 'target_user_name'),
      targetApplicationId: _optStr(json, 'target_application_id'),
      reason: _optStr(json, 'reason'),
      summary: _optStr(json, 'summary') ?? '',
      createdAt: _optDate(json, 'created_at') ?? _epochUtc,
    );
  }

  final String id;
  final String adminId;
  final String adminName;
  final String actionType;
  final String targetUserId;
  final String? targetUserName;
  final String? targetApplicationId;
  final String? reason;
  final String summary;
  final DateTime createdAt;
}

/// Data pengguna administratif untuk `UI-ADMIN-003` (tanpa token/password/isi order).
class AdminUserDto {
  const AdminUserDto({
    required this.id,
    required this.email,
    required this.displayName,
    required this.role,
    required this.isActive,
    required this.emailVerified,
    required this.createdAt,
    required this.activeOrderIndicator,
    this.recentLogs = const [],
  });

  factory AdminUserDto.fromJson(Map<String, Object?> json) {
    final id = _reqStr(json, 'id');
    final indicatorRaw = json['active_order_indicator'];
    return AdminUserDto(
      id: id,
      email: _optStr(json, 'email') ?? '',
      displayName: _optStr(json, 'display_name') ?? 'Pengguna',
      role: KcAccountRole.fromWireValue(_optStr(json, 'role') ?? 'customer'),
      isActive: json['is_active'] != false,
      emailVerified: json['email_verified'] == true,
      createdAt: _optDate(json, 'created_at') ?? _epochUtc,
      activeOrderIndicator: indicatorRaw is Map
          ? ActiveOrderIndicatorDto.fromJson(
              Map<String, Object?>.from(indicatorRaw),
            )
          : ActiveOrderIndicatorDto.empty(id),
      recentLogs: _optList(json, 'recent_logs')
          .map((e) => AdminActionLogDto.fromJson(Map<String, Object?>.from(e)))
          .toList(),
    );
  }

  final String id;
  final String email;
  final String displayName;
  final KcAccountRole role;
  final bool isActive;
  final bool emailVerified;
  final DateTime createdAt;
  final ActiveOrderIndicatorDto activeOrderIndicator;
  final List<AdminActionLogDto> recentLogs;

  String get roleLabel => switch (role) {
    KcAccountRole.customer => 'Customer',
    KcAccountRole.owner => 'Pemilik Kantin',
    KcAccountRole.admin => 'Admin',
  };
}

/// Informasi dasar kantin READ-ONLY untuk `UI-ADMIN-004` (`ADMIN-004`).
/// Tidak memuat menu, transaksi, atau operasi mutasi.
class AdminStallDto {
  const AdminStallDto({
    required this.id,
    required this.name,
    required this.campus,
    required this.block,
    required this.isListed,
    required this.isOpen,
    required this.ownerId,
    required this.ownerName,
    required this.ownerEmail,
    required this.ownerIsActive,
    this.description = '',
    this.waitMinutes = 0,
    this.hasPhoto = false,
    this.schedules = const [],
    this.updatedAt,
  });

  factory AdminStallDto.fromJson(Map<String, Object?> json) {
    return AdminStallDto(
      id: _reqStr(json, 'id'),
      name: _reqStr(json, 'name'),
      campus: _optStr(json, 'campus') ?? '',
      block: _optStr(json, 'block') ?? '',
      description: _optStr(json, 'description') ?? '',
      waitMinutes: _optInt(json, 'wait_minutes') ?? 0,
      isListed: json['is_listed'] == true,
      isOpen: json['is_open'] == true,
      hasPhoto: json['has_photo'] == true,
      ownerId: _optStr(json, 'owner_id') ?? '',
      ownerName: _optStr(json, 'owner_name') ?? 'Pemilik Kantin',
      ownerEmail: _optStr(json, 'owner_email') ?? '',
      ownerIsActive: json['owner_is_active'] != false,
      schedules: _optList(json, 'schedules')
          .map((e) => StallScheduleDto.fromJson(Map<String, Object?>.from(e)))
          .toList(),
      updatedAt: _optDate(json, 'updated_at'),
    );
  }

  final String id;
  final String name;
  final String campus;
  final String block;
  final String description;
  final int waitMinutes;
  final bool isListed;
  final bool isOpen;
  final bool hasPhoto;
  final String ownerId;
  final String ownerName;
  final String ownerEmail;
  final bool ownerIsActive;
  final List<StallScheduleDto> schedules;
  final DateTime? updatedAt;
}

final DateTime _epochUtc = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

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

DateTime? _optDate(Map<String, Object?> json, String key) {
  final raw = _optStr(json, key);
  if (raw == null) return null;
  return DateTime.tryParse(raw)?.toUtc();
}

List<Map<dynamic, dynamic>> _optList(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is! List) return const [];
  return raw.whereType<Map<dynamic, dynamic>>().toList();
}
