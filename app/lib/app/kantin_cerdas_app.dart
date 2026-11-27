import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:kantin_cerdas/app/bootstrap_page.dart';
import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

class KantinCerdasApp extends StatelessWidget {
  const KantinCerdasApp({super.key});

  static const String appTitle = 'Kantin Cerdas';
  static const Locale indonesiaLocale = Locale('id', 'ID');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: KcTheme.light,
      darkTheme: KcTheme.dark,
      themeMode: ThemeMode.system,
      locale: indonesiaLocale,
      supportedLocales: const [indonesiaLocale],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const BootstrapPage(),
    );
  }
}
