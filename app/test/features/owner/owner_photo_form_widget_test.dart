import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/features/owner/application/owner_state.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_menu_form_page.dart';
import 'package:kantin_cerdas/features/owner/presentation/pages/owner_stall_profile_page.dart';
import 'package:kantin_cerdas/shared/widgets/kc_confirm_sheet.dart';

const _photo = AssetImage('assets/images/logos/app_logo.png');
const _category = OwnerCategoryDto(
  id: 'qa-category',
  stallId: 'qa-stall',
  name: 'Makanan',
);
const _menu = OwnerMenuDto(
  id: 'qa-menu',
  stallId: 'qa-stall',
  categoryId: 'qa-category',
  categoryName: 'Makanan',
  name: 'Nasi',
  price: 10000,
  isAvailable: true,
  isArchived: false,
  hasPhoto: true,
);

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

void main() {
  testWidgets(
    'Foto kantin dapat dipilih sebelum pembuatan dan batal tidak menyimpan',
    (tester) async {
      var hasPendingPhoto = false;
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => OwnerStallProfilePage(
              stall: null,
              schedules: const [],
              publishEligibility: OwnerPublishEligibilityDto.empty(),
              onPublishStall: () {},
              onToggleOpen: (_) {},
              onPickPhoto: () => setState(() => hasPendingPhoto = true),
              onDiscardPhoto: () => setState(() => hasPendingPhoto = false),
              hasPendingPhoto: hasPendingPhoto,
              photoProvider: hasPendingPhoto ? _photo : null,
              onSaveStall:
                  ({
                    required name,
                    required campus,
                    required block,
                    required description,
                    required waitMinutes,
                    required isNew,
                  }) async {
                    expect(isNew, isTrue);
                    expect(hasPendingPhoto, isTrue);
                    saves++;
                    return true;
                  },
            ),
          ),
        ),
      );
      await _tapVisible(tester, find.text('Pilih Foto Kantin (Opsional)'));
      await tester.pumpAndSettle();
      expect(find.text('Foto baru belum disimpan.'), findsOneWidget);
      expect(find.bySemanticsLabel('Pratinjau foto kantin'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Kantin QA');
      await tester.enterText(fields.at(1), 'USU');
      await tester.enterText(fields.at(2), 'Blok QA');
      final save = find.text('Simpan & Buat Kantin');
      await _tapVisible(tester, save);
      await tester.pumpAndSettle();
      expect(find.text('Simpan foto kantin?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(saves, 0);

      await _tapVisible(tester, save);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(KcConfirmSheet),
          matching: find.widgetWithText(FilledButton, 'Simpan'),
        ),
      );
      await tester.pumpAndSettle();
      expect(saves, 1);
    },
  );

  testWidgets(
    'Foto menu gagal tetap dapat dicoba ulang, lalu dibatalkan tanpa menghapus foto lama',
    (tester) async {
      var hasPendingPhoto = false;
      String? error;
      final upload = Completer<void>();
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => StatefulBuilder(
                      builder: (context, setState) => OwnerMenuFormPage(
                        categories: const [_category],
                        existingMenu: _menu,
                        photoProvider: _photo,
                        hasPendingPhoto: hasPendingPhoto,
                        photoError: error,
                        onPickPhoto: () =>
                            setState(() => hasPendingPhoto = true),
                        onDiscardPhoto: () => setState(() {
                          hasPendingPhoto = false;
                          error = null;
                        }),
                        onSave:
                            ({
                              required name,
                              required categoryId,
                              required price,
                              required isAvailable,
                              required description,
                            }) async {
                              saves++;
                              await upload.future;
                              if (context.mounted) {
                                setState(
                                  () => error =
                                      'Foto belum tersimpan. Coba lagi.',
                                );
                              }
                              return false;
                            },
                      ),
                    ),
                  ),
                ),
                child: const Text('Buka Edit Menu'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buka Edit Menu'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Foto menu'), findsOneWidget);
      await _tapVisible(tester, find.text('Pilih Foto Menu (Opsional)'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Pratinjau foto menu'), findsOneWidget);
      await _tapVisible(tester, find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Ganti foto menu?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(KcConfirmSheet),
          matching: find.widgetWithText(FilledButton, 'Simpan'),
        ),
      );
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Edit Menu'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      expect(saves, 1);

      upload.complete();
      await tester.pumpAndSettle();
      expect(find.text('Foto belum tersimpan. Coba lagi.'), findsOneWidget);
      expect(find.text('Foto baru belum disimpan.'), findsOneWidget);
      await _tapVisible(tester, find.text('Batalkan pilihan foto'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Foto menu'), findsOneWidget);
      expect(find.bySemanticsLabel('Pratinjau foto menu'), findsNothing);
      expect(find.text('Foto belum tersimpan. Coba lagi.'), findsNothing);
    },
  );
}
