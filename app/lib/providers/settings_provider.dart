import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings/app_prefs.dart';
import '../core/theme/theme_palette.dart';
import 'clock_provider.dart';

export '../core/theme/theme_palette.dart';

enum ThemeChoice { light, dark, auto }

/// 시간자동(auto)은 19시~7시를 다크로 본다. [night] 는 [isNightProvider] 값 —
/// 앱이 켜진 채 경계를 넘거나 다시 앞으로 오면 바뀐다(없으면 지금 시각으로 판단).
ThemeMode resolveThemeMode(ThemeChoice choice, {bool? night}) {
  switch (choice) {
    case ThemeChoice.light:
      return ThemeMode.light;
    case ThemeChoice.dark:
      return ThemeMode.dark;
    case ThemeChoice.auto:
      return (night ?? isNightAt(DateTime.now()))
          ? ThemeMode.dark
          : ThemeMode.light;
  }
}

final appPrefsProvider = Provider<AppPrefs>((ref) => AppPrefs());

ThemeChoice themeChoiceFromName(String? name) => ThemeChoice.values.firstWhere(
  (e) => e.name == name,
  orElse: () => ThemeChoice.auto,
);

ThemePalette paletteFromName(String? name) => ThemePalette.values.firstWhere(
  (e) => e.name == name,
  orElse: () => ThemePalette.classic,
);

/// 앱을 띄우기 전에 읽어 둔 저장값 — main 이 덮어쓴다. null 이면 기본값으로 시작해
/// 비동기로 읽는다. 저장된 다크·코랄을 기본값(시간 자동·기본 색)으로 그렸다가 바꾸면 첫
/// 화면이 200ms 동안 다른 색에서 넘어갔다. ProviderScope 를 새로 만들 때마다(다시 만들기)
/// 그때의 저장값을 다시 읽는다.
final initialThemeChoiceProvider = Provider<ThemeChoice?>((ref) => null);
final initialPaletteProvider = Provider<ThemePalette?>((ref) => null);

class ThemeController extends StateNotifier<ThemeChoice> {
  final AppPrefs _prefs;

  ThemeController(this._prefs, {ThemeChoice? initial})
    : super(initial ?? ThemeChoice.auto) {
    _load();
  }

  Future<void> _load() async {
    final saved = await _prefs.themeChoice();
    if (!mounted) return;
    state = themeChoiceFromName(saved);
  }

  Future<void> set(ThemeChoice choice) async {
    state = choice;
    await _prefs.setThemeChoice(choice.name);
  }
}

final themeControllerProvider =
    StateNotifierProvider<ThemeController, ThemeChoice>(
      (ref) => ThemeController(
        ref.watch(appPrefsProvider),
        initial: ref.watch(initialThemeChoiceProvider),
      ),
    );

class PaletteController extends StateNotifier<ThemePalette> {
  final AppPrefs _prefs;

  PaletteController(this._prefs, {ThemePalette? initial})
    : super(initial ?? ThemePalette.classic) {
    _load();
  }

  Future<void> _load() async {
    final saved = await _prefs.themePalette();
    if (!mounted) return; // 읽는 사이 스코프가 내려갔으면(테스트) 그대로 둔다.
    state = paletteFromName(saved);
  }

  Future<void> set(ThemePalette palette) async {
    state = palette;
    await _prefs.setThemePalette(palette.name);
  }
}

final paletteControllerProvider =
    StateNotifierProvider<PaletteController, ThemePalette>(
      (ref) => PaletteController(
        ref.watch(appPrefsProvider),
        initial: ref.watch(initialPaletteProvider),
      ),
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
