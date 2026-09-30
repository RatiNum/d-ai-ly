import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings/app_prefs.dart';

enum ThemeChoice { light, dark, auto }

/// 시간자동(auto)은 19시~7시를 다크로 본다.
ThemeMode resolveThemeMode(ThemeChoice choice) {
  switch (choice) {
    case ThemeChoice.light:
      return ThemeMode.light;
    case ThemeChoice.dark:
      return ThemeMode.dark;
    case ThemeChoice.auto:
      final hour = DateTime.now().hour;
      return (hour >= 19 || hour < 7) ? ThemeMode.dark : ThemeMode.light;
  }
}

final appPrefsProvider = Provider<AppPrefs>((ref) => AppPrefs());

class ThemeController extends StateNotifier<ThemeChoice> {
  final AppPrefs _prefs;

  ThemeController(this._prefs) : super(ThemeChoice.auto) {
    _load();
  }

  Future<void> _load() async {
    final saved = await _prefs.themeChoice();
    state = ThemeChoice.values.firstWhere(
      (e) => e.name == saved,
      orElse: () => ThemeChoice.auto,
    );
  }

  Future<void> set(ThemeChoice choice) async {
    state = choice;
    await _prefs.setThemeChoice(choice.name);
  }
}

final themeControllerProvider =
    StateNotifierProvider<ThemeController, ThemeChoice>(
      (ref) => ThemeController(ref.watch(appPrefsProvider)),
    );

enum LanguageChoice { ko, en, system }

/// 앱 표시 언어. 기본 한국어(혼용 방지) — system 은 기기 언어 따름.
Locale? resolveLocale(LanguageChoice c) => switch (c) {
  LanguageChoice.ko => const Locale('ko'),
  LanguageChoice.en => const Locale('en'),
  LanguageChoice.system => null,
};

class LanguageController extends StateNotifier<LanguageChoice> {
  final AppPrefs _prefs;

  LanguageController(this._prefs) : super(LanguageChoice.ko) {
    _load();
  }

  Future<void> _load() async {
    final saved = await _prefs.languageChoice();
    state = LanguageChoice.values.firstWhere(
      (e) => e.name == saved,
      orElse: () => LanguageChoice.ko,
    );
  }

  Future<void> set(LanguageChoice choice) async {
    state = choice;
    await _prefs.setLanguageChoice(choice.name);
  }
}

final languageControllerProvider =
    StateNotifierProvider<LanguageController, LanguageChoice>(
      (ref) => LanguageController(ref.watch(appPrefsProvider)),
    );

final onboardedProvider = FutureProvider<bool>((ref) async {
  return ref.watch(appPrefsProvider).isOnboarded();
});
