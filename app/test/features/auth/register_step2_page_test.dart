import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/auth/presentation/pages/register_step2_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_primary_button.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

Widget _buildTestApp(Widget child, {ThemeData? theme, double textScale = 1.0}) {
  return MaterialApp(
    theme: theme ?? KcTheme.light,
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: child,
    ),
  );
}

void main() {
  testWidgets(
    'UI-AUTH-002B merender tepat urutan elemen 1-9, progres 2/2 aktif primary, '
    'tanpa tombol Lewati/skip, dan placeholder tidak lolos Selesaikan Pendaftaran',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var completeCalls = 0;

      await tester.pumpWidget(
        _buildTestApp(
          RegisterStep2Page(onCompletePressed: () => completeCalls++),
        ),
      );

      expect(find.byType(Card), findsNothing);
      expect(find.byType(KcPrimaryButton), findsOneWidget);

      // Dilarang ada tombol Lewati / Skip
      expect(find.textContaining('Lewati'), findsNothing);
      expect(find.textContaining('Skip'), findsNothing);

      // Kedua segmen progres aktif memakai warna primary
      for (final idx in [1, 2]) {
        final seg = tester.widget<Container>(
          find.byKey(ValueKey<String>('auth-step-segment-$idx')),
        );
        expect(
          (seg.decoration! as BoxDecoration).color,
          KcTheme.light.colorScheme.primary,
        );
      }

      // Verifikasi urutan vertikal ketat 1 -> 9
      final orderedFinders = <Finder>[
        find.text('Langkah 2 dari 2'),
        find.byKey(const ValueKey<String>('auth-step-segment-1')),
        find.text('Lengkapi profil'),
        find.text('Satu langkah lagi, tambahkan foto profilmu.'),
        find.byKey(const ValueKey<String>('register-avatar-preview')),
        find.text('Pilih foto profil'),
        find.text('Foto profil wajib untuk menyelesaikan pendaftaran.'),
        find.text('Selesaikan Pendaftaran'),
        find.text('Foto dapat diubah kembali melalui profil.'),
      ];
      final ys = orderedFinders.map((f) => tester.getTopLeft(f).dy).toList();
      for (var i = 1; i < ys.length; i++) {
        expect(
          ys[i],
          greaterThan(ys[i - 1]),
          reason: 'Elemen urutan ${i + 1} harus berada di bawah elemen $i',
        );
      }

      expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);

      // Menekan Selesaikan Pendaftaran saat masih placeholder TIDAK boleh sukses
      await tester.tap(find.text('Selesaikan Pendaftaran'));
      await tester.pump();
      expect(completeCalls, 0);
      expect(
        find.text(
          'Tambahkan foto profil yang valid terlebih dahulu untuk menyelesaikan pendaftaran.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'R03 & R04: Foto default Google tampil langsung, dapat diselesaikan, '
    'dan mengganti foto Google memunculkan dialog konfirmasi',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var pickCalls = 0;
      var completeCalls = 0;
      const samplePhoto = AssetImage('assets/images/logos/app_logo.png');

      await tester.pumpWidget(
        _buildTestApp(
          RegisterStep2Page(
            photoProvider: samplePhoto,
            isGooglePhoto: true,
            onPickPhotoPressed: () => pickCalls++,
            onCompletePressed: () => completeCalls++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Foto Google tampil (bukan placeholder) dan dapat langsung selesai
      expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
      await tester.tap(find.text('Selesaikan Pendaftaran'));
      await tester.pump();
      expect(completeCalls, 1);

      // Klik Pilih foto profil -> muncul konfirmasi "Ganti foto profil dari Google?"
      await tester.tap(find.text('Pilih foto profil'));
      await tester.pumpAndSettle();
      expect(find.text('Ganti foto profil dari Google?'), findsOneWidget);

      // Batal mempertahankan foto Google (onPickPhotoPressed tidak dipanggil)
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(pickCalls, 0);

      // Konfirmasi Ganti Foto memanggil onPickPhotoPressed
      await tester.tap(find.text('Pilih foto profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ganti Foto'));
      await tester.pumpAndSettle();
      expect(pickCalls, 1);
    },
  );

  testWidgets(
    'RegisterStep2Page lulus Light & Dark mode, lebar 320dp, text scale 1.5x, dan loading anti double-tap',
    (WidgetTester tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const samplePhoto = AssetImage('assets/images/logos/app_logo.png');

      for (final scenario in [
        (theme: KcTheme.light, size: const Size(320, 568), scale: 1.0),
        (theme: KcTheme.dark, size: const Size(320, 640), scale: 1.5),
        (theme: KcTheme.dark, size: const Size(1024, 768), scale: 1.0),
      ]) {
        tester.view.physicalSize = scenario.size;
        tester.view.devicePixelRatio = 1.0;

        var calls = 0;
        await tester.pumpWidget(
          _buildTestApp(
            RegisterStep2Page(
              photoProvider: samplePhoto,
              isLoading: true,
              photoErrorText: 'Gagal mengunggah foto. Coba lagi.',
              onCompletePressed: () => calls++,
            ),
            theme: scenario.theme,
            textScale: scenario.scale,
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('Gagal mengunggah foto. Coba lagi.'), findsOneWidget);
        expect(
          tester.getSize(find.byType(FilledButton)).width,
          lessThanOrEqualTo(RegisterStep2Page.maxContentWidth),
        );

        await tester.ensureVisible(find.byType(FilledButton));
        await tester.pump();
        await tester.tap(find.byType(FilledButton));
        await tester.pump();
        expect(calls, 0);
      }
    },
  );
}
