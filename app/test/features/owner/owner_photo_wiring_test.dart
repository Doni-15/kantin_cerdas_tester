import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/core/cache/kc_account_media_cache.dart';
import 'package:kantin_cerdas/core/config/app_config.dart';
import 'package:kantin_cerdas/core/network/kc_api_exception.dart';
import 'package:kantin_cerdas/core/network/kc_http_client.dart';
import 'package:kantin_cerdas/features/auth/application/auth_controller.dart';
import 'package:kantin_cerdas/features/notifications/data/clients/realtime_sse_client.dart';
import 'package:kantin_cerdas/features/notifications/data/models/notification_models.dart';
import 'package:kantin_cerdas/features/owner/data/owner_photo_picker.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_form_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_shell_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/widgets/owner_optional_photo_field.dart';

final _selectedPhoto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);
final _oldPhoto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNg+M8AAAICAQB7CYF4AAAAAElFTkSuQmCC',
);

class _Picker extends OwnerPhotoPicker {
  bool canceled = false;
  Completer<OwnerPhoto?>? heldSelection;

  @override
  Future<OwnerPhoto?> pick() async {
    if (heldSelection case final selection?) return selection.future;
    return canceled ? null : (bytes: _selectedPhoto, contentType: 'image/png');
  }
}

class _IdleSse implements KcSseClient {
  final _events = StreamController<RealtimeSseEvent>.broadcast();

  @override
  Stream<RealtimeSseEvent> connect({
    required String bearerToken,
    int afterSeq = 0,
  }) => _events.stream;

  @override
  void close() => unawaited(_events.close());
}

class _OwnerPhotoTransport implements KcHttpTransport {
  static const menuId = 'e58fa356-280d-4789-962b-1f2e6a7ebfec';
  static const stallId = '69b80f02-d77c-4204-aa9b-8180f9603124';

  var menuCreated = false;
  var menuPhotoSaved = false;
  var stallPhotoReplaced = false;
  var menuPhotoTimeout = true;
  var loseStallResponse = false;
  final writes = <String>[];
  final photoDownloads = <String>[];

  Map<String, Object?> get _stall => {
    'stall': {
      'id': stallId,
      'name': 'Kantin QA',
      'campus': 'Kampus QA',
      'block': 'Blok QA',
      'has_photo': true,
    },
  };

  Map<String, Object?> get _menu => {
    'id': menuId,
    'stall_id': stallId,
    'name': 'Menu QA',
    'category_id': 'category-qa',
    'category_name': 'Makanan',
    'price': 10000,
    'is_available': true,
    'has_photo': menuPhotoSaved,
  };

  @override
  Future<KcHttpResponse> send({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    Uint8List? body,
    required Duration timeout,
  }) async {
    final path = uri.path;
    if (path == '/v1/auth/login') {
      return _json({
        'access_token': 'owner-test-session',
        'refresh_token': 'owner-test-refresh',
        'expires_at': '2100-01-01T00:00:00Z',
        'account': {
          'id': 'owner-qa',
          'email': 'owner@example.test',
          'display_name': 'Owner QA',
          'role': 'owner',
          'profile_complete': true,
        },
      });
    }
    if (path.startsWith('/v1/owner/')) {
      expect(headers['authorization'], 'Bearer owner-test-session');
    }
    if ((path == '/v1/owner/stall/photo' ||
        path == '/v1/owner/menus/$menuId/photo')) {
      final stall = path.endsWith('stall/photo');
      if (method == 'GET') {
        photoDownloads.add(path);
        return _image(
          stall && !stallPhotoReplaced ? _oldPhoto : _selectedPhoto,
        );
      }
      writes.add('$method $path');
      expect(method, 'PUT');
      expect(headers['content-type'], 'image/png');
      expect(body, orderedEquals(_selectedPhoto));
      if (stall) {
        stallPhotoReplaced = true;
        if (loseStallResponse) throw KcApiException.timeout();
      } else {
        expect(menuCreated, isTrue);
        if (menuPhotoTimeout) {
          menuPhotoTimeout = false;
          throw KcApiException.timeout();
        }
        menuPhotoSaved = true;
      }
      return _image(_selectedPhoto);
    }
    if (method == 'POST' && path == '/v1/owner/menus') {
      writes.add('$method $path');
      menuCreated = true;
      return _json(_menu);
    }
    if (method == 'PUT' && path == '/v1/owner/menus/$menuId') {
      writes.add('$method $path');
      return _json(_menu);
    }
    if (method == 'PUT' && path == '/v1/owner/stall') {
      writes.add('$method $path');
      return _json(_stall);
    }
    return _json(switch (path) {
      '/v1/owner/dashboard' || '/v1/owner/stall' => _stall,
      '/v1/owner/categories' => {
        'items': [
          {'id': 'category-qa', 'name': 'Makanan'},
        ],
      },
      '/v1/owner/menus' => {
        'items': [
          if (menuCreated && uri.queryParameters['archived'] != 'true') _menu,
        ],
      },
      _ => {'items': []},
    });
  }

  @override
  void close() {}
}

KcHttpResponse _image(Uint8List bytes) => KcHttpResponse(
  statusCode: 200,
  headers: const {'content-type': 'image/jpeg'},
  bodyBytes: bytes,
);

KcHttpResponse _json(Object? data) => KcHttpResponse(
  statusCode: 200,
  headers: const {'content-type': 'application/json'},
  bodyBytes: Uint8List.fromList(
    utf8.encode(jsonEncode({'success': true, 'data': data})),
  ),
);

Future<ProviderContainer> _mount(
  WidgetTester tester,
  _OwnerPhotoTransport transport,
  _Picker picker,
) async {
  final sse = _IdleSse();
  addTearDown(sse.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        kcHttpTransportProvider.overrideWithValue(transport),
        ownerPhotoPickerProvider.overrideWithValue(picker),
        kcSseClientProvider.overrideWithValue(sse),
      ],
      child: const KantinCerdasApp(autoRestoreSession: false),
    ),
  );
  await tester.pumpAndSettle();
  final scope = ProviderScope.containerOf(
    tester.element(find.byType(KantinCerdasApp)),
  );
  await scope
      .read(authControllerProvider.notifier)
      .login(email: 'owner@example.test', password: 'OwnerPassword#123');
  await tester.pumpAndSettle();
  expect(find.byType(OwnerShellPage), findsOneWidget);
  return scope;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _confirmMenuPhoto(WidgetTester tester) async {
  await _tap(tester, find.text('Simpan'));
  expect(find.text('Simpan foto menu?'), findsOneWidget);
  await _tap(tester, find.widgetWithText(FilledButton, 'Simpan').last);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'picker rejects oversize and mislabeled non-image before upload',
    () async {
      for (final bytes in [
        Uint8List(2 * 1024 * 1024 + 1),
        Uint8List.fromList(utf8.encode('fake image')),
      ]) {
        final picker = OwnerPhotoPicker(
          selectFile: () async =>
              XFile.fromData(bytes, name: 'image.png', mimeType: 'image/png'),
        );
        await expectLater(picker.pick(), throwsFormatException);
      }
      final picker = OwnerPhotoPicker(
        selectFile: () async =>
            XFile.fromData(_selectedPhoto, name: 'image.jpg'),
      );
      final photo = await picker.pick();
      expect(photo?.contentType, 'image/png');
      expect(photo?.bytes, orderedEquals(_selectedPhoto));
    },
  );

  testWidgets(
    'menu photo timeout keeps draft and retry uses returned menu ID',
    (tester) async {
      final transport = _OwnerPhotoTransport();
      final picker = _Picker();
      final scope = await _mount(tester, transport, picker);
      final origin = scope.read(kcAppConfigProvider).apiBaseUrl;
      final cache = scope.read(kcAccountMediaCacheProvider);
      const id = _OwnerPhotoTransport.menuId;
      cache.put(
        envOrigin: origin,
        accountId: 'owner-qa',
        resourceKey: 'menu:$id',
        bytes: _oldPhoto,
      );

      await _tap(tester, find.text('Menu'));
      await _tap(tester, find.byTooltip('Tambah Menu'));
      expect(find.byType(OwnerMenuFormPage), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Menu QA');
      await tester.enterText(fields.at(1), '10000');
      FocusManager.instance.primaryFocus?.unfocus();
      await _tap(tester, find.text('Pilih Foto Menu (Opsional)'));
      expect(find.text('Foto baru belum disimpan.'), findsOneWidget);
      expect(transport.writes, isEmpty);

      await _confirmMenuPhoto(tester);
      expect(find.byType(OwnerMenuFormPage), findsOneWidget);
      expect(
        find.textContaining('Hasil unggah foto belum dapat dipastikan'),
        findsOneWidget,
      );
      expect(find.text('Foto baru belum disimpan.'), findsOneWidget);
      expect(transport.writes, [
        'POST /v1/owner/menus',
        'PUT /v1/owner/menus/$id/photo',
      ]);
      expect(
        cache.get(
          envOrigin: origin,
          accountId: 'owner-qa',
          resourceKey: 'menu:$id',
        ),
        orderedEquals(_oldPhoto),
      );

      await _confirmMenuPhoto(tester);
      expect(find.byType(OwnerMenuFormPage), findsNothing);
      expect(transport.writes, [
        'POST /v1/owner/menus',
        'PUT /v1/owner/menus/$id/photo',
        'PUT /v1/owner/menus/$id',
        'PUT /v1/owner/menus/$id/photo',
      ]);
      expect(
        cache.get(
          envOrigin: origin,
          accountId: 'owner-qa',
          resourceKey: 'menu:$id',
        ),
        isNull,
      );
      expect(
        cache.get(
          envOrigin: origin,
          accountId: 'owner-qa',
          resourceKey: 'owner-menu:$id',
        ),
        orderedEquals(_selectedPhoto),
      );
    },
  );

  testWidgets(
    'unpublished stall preview reconciles on discard after lost response',
    (tester) async {
      final transport = _OwnerPhotoTransport();
      final picker = _Picker();
      await _mount(tester, transport, picker);
      await _tap(tester, find.text('Kantin'));
      final photoField = find.byType(OwnerOptionalPhotoField);
      expect(transport.photoDownloads, ['/v1/owner/stall/photo']);
      Uint8List? displayed() =>
          (tester.widget<OwnerOptionalPhotoField>(photoField).photo
                  as MemoryImage?)
              ?.bytes;
      expect(displayed(), orderedEquals(_oldPhoto));

      picker.canceled = true;
      await _tap(tester, find.text('Pilih Foto Kantin (Opsional)'));
      expect(displayed(), orderedEquals(_oldPhoto));
      picker.canceled = false;
      await _tap(tester, find.text('Pilih Foto Kantin (Opsional)'));
      expect(displayed(), orderedEquals(_selectedPhoto));
      await _tap(tester, find.text('Batalkan pilihan foto'));
      expect(displayed(), orderedEquals(_oldPhoto));
      expect(transport.writes, isEmpty);

      await _tap(tester, find.text('Pilih Foto Kantin (Opsional)'));
      transport.loseStallResponse = true;
      await _tap(tester, find.text('Simpan Perubahan'));
      expect(find.text('Ganti foto kantin?'), findsOneWidget);
      await _tap(tester, find.widgetWithText(FilledButton, 'Simpan'));
      expect(transport.writes, [
        'PUT /v1/owner/stall',
        'PUT /v1/owner/stall/photo',
      ]);
      expect(
        find.textContaining('Data tersimpan. Hasil unggah foto'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Batalkan pilihan foto'));
      expect(displayed(), orderedEquals(_selectedPhoto));
      expect(transport.photoDownloads, List.filled(2, '/v1/owner/stall/photo'));
      expect(find.text('Foto baru belum disimpan.'), findsNothing);
    },
  );

  testWidgets('late picker result is discarded on logout and relogin', (
    tester,
  ) async {
    final transport = _OwnerPhotoTransport();
    final picker = _Picker();
    final scope = await _mount(tester, transport, picker);
    await _tap(tester, find.text('Kantin'));
    final selection = Completer<OwnerPhoto?>();
    picker.heldSelection = selection;
    await tester.tap(find.text('Pilih Foto Kantin (Opsional)'));
    await tester.pump();
    expect(find.text('Memilih Foto...'), findsOneWidget);

    final auth = scope.read(authControllerProvider.notifier);
    await auth.logout();
    await tester.pumpAndSettle();
    await auth.login(
      email: 'owner@example.test',
      password: 'OwnerPassword#123',
    );
    await tester.pumpAndSettle();
    selection.complete((bytes: _selectedPhoto, contentType: 'image/png'));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Kantin'));
    final field = tester.widget<OwnerOptionalPhotoField>(
      find.byType(OwnerOptionalPhotoField),
    );
    expect(field.hasPendingPhoto, isFalse);
    expect((field.photo as MemoryImage?)?.bytes, orderedEquals(_oldPhoto));
    expect(transport.writes, isEmpty);
  });
}
