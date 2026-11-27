import 'package:kantin_cerdas_backend/src/core/auth/auth_guard.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/application/ai_service.dart';
import 'package:kantin_cerdas_backend/src/modules/ai/domain/ai_errors.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/auth_gateway.dart';
import 'package:kantin_cerdas_backend/src/modules/auth/domain/avatar_store.dart';
import 'package:shelf/shelf.dart';

class AiRouteContext {
  const AiRouteContext({
    required this.auth,
    required this.avatars,
    required this.service,
  });

  final AuthGateway auth;
  final AvatarStore avatars;
  final AiService service;

  Future<AuthAccount> requireCustomerActor(Request request) async {
    final actor = await auth.account(requireBearer(request));
    if (actor.displayName == null || !await avatars.exists(actor.id)) {
      throw AuthFailure.profileIncomplete;
    }
    if (actor.role != AccountRole.customer && actor.role != AccountRole.owner) {
      throw const AiFailure(AiFailureCode.customerRoleRequired);
    }
    return actor;
  }
}
