import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

const _androidPackageName = 'id.kantincerdas.app';

void registerAuthLinkRoutes(
  Router router, {
  required List<String> certificateFingerprints,
}) {
  if (certificateFingerprints.isNotEmpty) {
    final assetLinksBody = jsonEncode([
      {
        'relation': ['delegate_permission/common.handle_all_urls'],
        'target': {
          'namespace': 'android_app',
          'package_name': _androidPackageName,
          'sha256_cert_fingerprints': certificateFingerprints,
        },
      },
    ]);

    router.get(
      '/.well-known/assetlinks.json',
      (Request request) => Response.ok(
        assetLinksBody,
        headers: {
          'content-type': 'application/json',
          'cache-control': 'no-store',
        },
      ),
    );
  }

  router.get(
    '/auth/verify-email',
    (Request request) => _fallbackPage(title: 'Verifikasi alamat email'),
  );

  router.get(
    '/auth/reset-password',
    (Request request) => _fallbackPage(title: 'Reset password'),
  );

  router.get(
    '/auth/change-email',
    (Request request) => _fallbackPage(title: 'Konfirmasi perubahan email'),
  );
}

Response _fallbackPage({required String title}) {
  final body =
      '''
<!DOCTYPE html>
<html lang="id">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="referrer" content="no-referrer">
  <title>$title - Kantin Cerdas</title>
</head>
<body>
  <main>
    <h1>Kantin Cerdas</h1>
    <h2>$title</h2>
    <p>
      Untuk melanjutkan, pastikan aplikasi Kantin Cerdas
      sudah terpasang pada perangkat Android Anda.
    </p>
    <p>
      Buka kembali tautan dari email menggunakan
      perangkat yang memiliki aplikasi Kantin Cerdas.
    </p>
    <p>
      Belum ada perubahan yang dilakukan pada akun Anda.
    </p>
  </main>
</body>
</html>
''';

  return Response.ok(
    body,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': 'no-store',
      'referrer-policy': 'no-referrer',
      'x-content-type-options': 'nosniff',
      'x-frame-options': 'DENY',
      'content-security-policy':
          "default-src 'none'; "
          "frame-ancestors 'none'; "
          "base-uri 'none'; "
          "form-action 'none'",
    },
  );
}
