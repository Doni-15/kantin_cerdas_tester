import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Controller preferensi tema aplikasi lintas seluruh area (Customer, Owner,
/// Admin). Default mengikuti sistem (`ThemeMode.system`).
class KcThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.system;

  void setThemeMode(ThemeMode mode) {
    state = mode;
  }
}

final kcThemeModeProvider = NotifierProvider<KcThemeModeController, ThemeMode>(
  KcThemeModeController.new,
);
