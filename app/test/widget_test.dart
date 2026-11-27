import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kantin_cerdas/app/bootstrap_page.dart';
import 'package:kantin_cerdas/app/kantin_cerdas_app.dart';
import 'package:kantin_cerdas/main.dart' as app;
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

void main() {
  testWidgets('Entry point main() merender ProviderScope, KantinCerdasApp, dan '
      'BootstrapPage tanpa backend maupun Counter Demo', (
    WidgetTester tester,
  ) async {
    app.main();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ProviderScope), findsOneWidget);
    expect(find.byType(KantinCerdasApp), findsOneWidget);
    expect(find.byType(BootstrapPage), findsOneWidget);
    expect(find.text('Kantin Cerdas'), findsOneWidget);

    final pageElement = tester.element(find.byType(BootstrapPage));
    expect(ProviderScope.containerOf(pageElement), isNotNull);

    expect(find.text('Flutter Demo'), findsNothing);
    expect(find.text('Flutter Demo Home Page'), findsNothing);
    expect(find.text('0'), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
  });

  testWidgets(
    'MaterialApp menggunakan judul Kantin Cerdas, KcTheme light/dark, '
    'ThemeMode.system, dan menonaktifkan debug banner',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: KantinCerdasApp()));

      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.title, 'Kantin Cerdas');
      expect(materialApp.debugShowCheckedModeBanner, isFalse);
      expect(materialApp.theme, same(KcTheme.light));
      expect(materialApp.darkTheme, same(KcTheme.dark));
      expect(materialApp.themeMode, ThemeMode.system);
      expect(materialApp.locale, const Locale('id', 'ID'));
      expect(materialApp.supportedLocales, contains(const Locale('id', 'ID')));
    },
  );

  testWidgets(
    'Locale aktual aplikasi adalah Bahasa Indonesia (id-ID) dengan delegasi '
    'Material aktif',
    (WidgetTester tester) async {
      await tester.pumpWidget(const ProviderScope(child: KantinCerdasApp()));

      final context = tester.element(find.byType(BootstrapPage));
      expect(Localizations.localeOf(context), const Locale('id', 'ID'));

      final materialL10n = MaterialLocalizations.of(context);
      expect(materialL10n.backButtonTooltip, 'Kembali');
      expect(materialL10n.cancelButtonLabel, 'Batal');
    },
  );

  testWidgets(
    'Tema aplikasi mengikuti brightness sistem dalam kondisi terang (light)',
    (WidgetTester tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const ProviderScope(child: KantinCerdasApp()));

      final context = tester.element(find.byType(BootstrapPage));
      final theme = Theme.of(context);
      final statusColors = KcStatusColors.of(context);

      expect(theme.brightness, Brightness.light);
      expect(theme.colorScheme.primary, KcColors.light.primary);
      expect(theme.scaffoldBackgroundColor, KcColors.light.surface);
      expect(theme.textTheme.bodyMedium?.fontFamily, KcTypography.fontFamily);
      expect(statusColors.info, KcStatusColors.light.info);
      expect(statusColors.infoContainer, KcStatusColors.light.infoContainer);
    },
  );

  testWidgets(
    'Tema aplikasi mengikuti brightness sistem dalam kondisi gelap (dark)',
    (WidgetTester tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const ProviderScope(child: KantinCerdasApp()));

      final context = tester.element(find.byType(BootstrapPage));
      final theme = Theme.of(context);
      final statusColors = KcStatusColors.of(context);

      expect(theme.brightness, Brightness.dark);
      expect(theme.colorScheme.primary, KcColors.dark.primary);
      expect(theme.scaffoldBackgroundColor, KcColors.dark.surface);
      expect(theme.textTheme.bodyMedium?.fontFamily, KcTypography.fontFamily);
      expect(statusColors.info, KcStatusColors.dark.info);
      expect(statusColors.infoContainer, KcStatusColors.dark.infoContainer);
    },
  );
}
