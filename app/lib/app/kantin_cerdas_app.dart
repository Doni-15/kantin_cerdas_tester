import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kantin_cerdas/app/kantin_cerdas_root.dart';
import 'package:kantin_cerdas/core/router/kc_app_router.dart';
import 'package:kantin_cerdas/core/router/kc_theme_controller.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

final kcAppRouterProvider = Provider(
  (ref) => createKcAppRouter(ref, KantinCerdasRoot.roleHome),
);

class KantinCerdasApp extends ConsumerWidget {
  const KantinCerdasApp({
    super.key,
    this.autoRestoreSession = true,
    this.initialDeepLink,
  });

  static const String appTitle = 'Kantin Cerdas';
  static const Locale indonesiaLocale = Locale('id', 'ID');

  final bool autoRestoreSession;
  final Uri? initialDeepLink;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(kcThemeModeProvider);
    final router = ref.watch(kcAppRouterProvider);

    return MaterialApp.router(
      routerConfig: router,
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: KcTheme.light,
      darkTheme: KcTheme.dark,
      themeMode: themeMode,
      locale: indonesiaLocale,
      supportedLocales: const [indonesiaLocale],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (_, child) => KantinCerdasRoot(
        autoRestoreSession: autoRestoreSession,
        initialDeepLink: initialDeepLink,
        rootNavigatorKey: router.routerDelegate.navigatorKey,
        child: child!,
      ),
    );
  }
}
