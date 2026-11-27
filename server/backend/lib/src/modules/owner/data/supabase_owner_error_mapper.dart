import 'package:kantin_cerdas_backend/src/core/errors/owner_errors.dart';
import 'package:kantin_cerdas_backend/src/infrastructure/supabase/supabase_rpc_helper.dart';
import 'package:supabase/supabase.dart';

OwnerFailure mapOwnerPostgrestException(PostgrestException error) {
  const mapping = {
    'KC_STALL_ALREADY_EXISTS': OwnerFailureCode.stallAlreadyExists,
    'KC_STALL_NOT_FOUND': OwnerFailureCode.stallNotFound,
    'KC_STALL_ALREADY_PUBLISHED': OwnerFailureCode.stallAlreadyPublished,
    'KC_STALL_NOT_PUBLISHED': OwnerFailureCode.stallNotPublished,
    'KC_PUBLISH_PROFILE_INCOMPLETE': OwnerFailureCode.publishProfileIncomplete,
    'KC_PUBLISH_MENU_REQUIRED': OwnerFailureCode.publishMenuRequired,
    'KC_UNPUBLISH_NOT_ALLOWED': OwnerFailureCode.unpublishNotAllowed,
    'KC_INVALID_SCHEDULE': OwnerFailureCode.invalidSchedule,
    'KC_CATEGORY_NOT_FOUND': OwnerFailureCode.categoryNotFound,
    'KC_CATEGORY_NAME_EXISTS': OwnerFailureCode.categoryNameExists,
    'KC_CATEGORY_NOT_EMPTY': OwnerFailureCode.categoryNotEmpty,
    'KC_MENU_NOT_FOUND': OwnerFailureCode.menuNotFound,
    'KC_ORDER_NOT_FOUND': OwnerFailureCode.orderNotFound,
    'KC_INVALID_ORDER_TRANSITION': OwnerFailureCode.invalidOrderTransition,
    'KC_REASON_REQUIRED': OwnerFailureCode.reasonRequired,
    'KC_COMPLETE_CONFIRMATION_REQUIRED':
        OwnerFailureCode.completeConfirmationRequired,
    'KC_INVALID_INPUT': OwnerFailureCode.invalidInput,
  };
  final code = matchPostgrestErrorToken(error, mapping);
  return code == null
      ? const OwnerFailure(OwnerFailureCode.unavailable)
      : OwnerFailure(code);
}
