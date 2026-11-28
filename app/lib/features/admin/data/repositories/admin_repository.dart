import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/admin/data/models/admin_models.dart';

/// Kontrak repository modul Admin sesuai endpoint aktual `/v1/admin/*`.
/// Tidak menyediakan endpoint mutasi kantin, menu, atau akses detail transaksi.
abstract interface class AdminRepository {
  Future<AdminDashboardSummaryDto> getDashboard({required String bearerToken});

  Future<List<AdminApplicationDto>> listApplications({
    required String bearerToken,
    String scope = 'pending',
    int limit = 30,
    int offset = 0,
  });

  Future<AdminApplicationDto> getApplication({
    required String bearerToken,
    required String applicationId,
  });

  Future<AdminApplicationDto> reviewApplication({
    required String bearerToken,
    required String applicationId,
    required String decision,
    String? rejectionReason,
  });

  Future<List<AdminUserDto>> listUsers({
    required String bearerToken,
    String? role,
    String? status,
    String query = '',
    int limit = 30,
    int offset = 0,
  });

  Future<AdminUserDto> getUser({
    required String bearerToken,
    required String userId,
  });

  Future<AdminUserDto> setUserActiveStatus({
    required String bearerToken,
    required String targetUserId,
    required bool isActive,
    String? reason,
  });

  Future<List<AdminStallDto>> listStalls({
    required String bearerToken,
    String query = '',
    int limit = 30,
    int offset = 0,
  });

  Future<AdminStallDto> getStall({
    required String bearerToken,
    required String stallId,
  });

  Future<List<AdminActionLogDto>> listActionLogs({
    required String bearerToken,
    String? targetUserId,
    int limit = 30,
    int offset = 0,
  });
}

class HttpAdminRepository implements AdminRepository {
  const HttpAdminRepository(this._client);

  final KcHttpClient _client;

  @override
  Future<AdminDashboardSummaryDto> getDashboard({
    required String bearerToken,
  }) async {
    return AdminDashboardSummaryDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/admin/dashboard',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<List<AdminApplicationDto>> listApplications({
    required String bearerToken,
    String scope = 'pending',
    int limit = 30,
    int offset = 0,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/admin/applications',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          'scope': scope,
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    );
    return _readItems(
      data,
    ).map((e) => AdminApplicationDto.fromJson(e)).toList();
  }

  @override
  Future<AdminApplicationDto> getApplication({
    required String bearerToken,
    required String applicationId,
  }) async {
    return AdminApplicationDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/admin/applications/$applicationId',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<AdminApplicationDto> reviewApplication({
    required String bearerToken,
    required String applicationId,
    required String decision,
    String? rejectionReason,
  }) async {
    final trimmedReason = rejectionReason?.trim();
    return AdminApplicationDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/admin/applications/$applicationId/review',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'decision': decision.trim().toLowerCase(),
            if (trimmedReason != null && trimmedReason.isNotEmpty)
              'rejection_reason': trimmedReason,
          },
        ),
      ),
    );
  }

  @override
  Future<List<AdminUserDto>> listUsers({
    required String bearerToken,
    String? role,
    String? status,
    String query = '',
    int limit = 30,
    int offset = 0,
  }) async {
    final trimmedQuery = query.trim();
    final data = _requireMap(
      await _client.getJson(
        '/admin/users',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          if (role != null && role.isNotEmpty) 'role': role,
          if (status != null && status.isNotEmpty) 'status': status,
          if (trimmedQuery.isNotEmpty) 'q': trimmedQuery,
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    );
    return _readItems(data).map((e) => AdminUserDto.fromJson(e)).toList();
  }

  @override
  Future<AdminUserDto> getUser({
    required String bearerToken,
    required String userId,
  }) async {
    return AdminUserDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/admin/users/$userId',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<AdminUserDto> setUserActiveStatus({
    required String bearerToken,
    required String targetUserId,
    required bool isActive,
    String? reason,
  }) async {
    final trimmedReason = reason?.trim();
    return AdminUserDto.fromJson(
      _requireMap(
        await _client.postJson(
          '/admin/users/$targetUserId/status',
          bearerToken: bearerToken,
          body: <String, Object?>{
            'is_active': isActive,
            if (trimmedReason != null && trimmedReason.isNotEmpty)
              'reason': trimmedReason,
          },
        ),
      ),
    );
  }

  @override
  Future<List<AdminStallDto>> listStalls({
    required String bearerToken,
    String query = '',
    int limit = 30,
    int offset = 0,
  }) async {
    final trimmedQuery = query.trim();
    final data = _requireMap(
      await _client.getJson(
        '/admin/stalls',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          if (trimmedQuery.isNotEmpty) 'q': trimmedQuery,
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    );
    return _readItems(data).map((e) => AdminStallDto.fromJson(e)).toList();
  }

  @override
  Future<AdminStallDto> getStall({
    required String bearerToken,
    required String stallId,
  }) async {
    return AdminStallDto.fromJson(
      _requireMap(
        await _client.getJson(
          '/admin/stalls/$stallId',
          bearerToken: bearerToken,
          deduplicate: true,
        ),
      ),
    );
  }

  @override
  Future<List<AdminActionLogDto>> listActionLogs({
    required String bearerToken,
    String? targetUserId,
    int limit = 30,
    int offset = 0,
  }) async {
    final data = _requireMap(
      await _client.getJson(
        '/admin/action-logs',
        bearerToken: bearerToken,
        deduplicate: true,
        queryParameters: <String, String>{
          if (targetUserId != null && targetUserId.isNotEmpty)
            'target_user_id': targetUserId,
          'limit': '$limit',
          'offset': '$offset',
        },
      ),
    );
    return _readItems(data).map((e) => AdminActionLogDto.fromJson(e)).toList();
  }

  Map<String, Object?> _requireMap(Object? data) {
    if (data is Map) return Map<String, Object?>.from(data);
    throw KcApiException.invalidResponse();
  }

  List<Map<String, Object?>> _readItems(Map<String, Object?> data) {
    final raw = data['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => Map<String, Object?>.from(e))
        .toList();
  }
}

final adminRepositoryProvider = Provider<AdminRepository>(
  (ref) => HttpAdminRepository(ref.watch(kcHttpClientProvider)),
);
