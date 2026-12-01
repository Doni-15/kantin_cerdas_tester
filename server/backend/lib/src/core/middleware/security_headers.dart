import 'package:shelf/shelf.dart';
import 'package:kantin_cerdas_backend/src/core/config/security_config.dart';

Middleware securityHeaders(SecurityConfig config) {
  return (Handler innerHandler) {
    return (Request request) async {
      final response = await innerHandler(request);

      if (!config.enableSecurityHeaders) {
        return response;
      }

      const defaultCsp = "frame-ancestors 'self'";
      final existingCsp = response.headers['content-security-policy']?.trim();
      final existingFrameOptions = response.headers['x-frame-options']
          ?.trim()
          .toUpperCase();
      final existingReferrerPolicy = response.headers['referrer-policy']
          ?.trim()
          .toLowerCase();

      final effectiveCsp =
          existingCsp == null ||
              existingCsp.isEmpty ||
              existingCsp == defaultCsp
          ? defaultCsp
          : '$defaultCsp, $existingCsp';

      return response.change(
        headers: {
          'X-Content-Type-Options': 'nosniff',

          'X-Frame-Options': existingFrameOptions == 'DENY'
              ? 'DENY'
              : 'SAMEORIGIN',

          'Referrer-Policy': existingReferrerPolicy == 'no-referrer'
              ? 'no-referrer'
              : 'strict-origin-when-cross-origin',

          'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',

          'Content-Security-Policy': effectiveCsp,
        },
      );
    };
  };
}
