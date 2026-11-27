import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'preferences.g.dart';

typedef Preferences = ({ThemeMode themeMode, Locale? locale});

/// Device preferences survive sign-out and user switches, unlike the
/// business database, so they live in shared preferences.
@Riverpod(keepAlive: true)
SharedPreferences? sharedPreferences(Ref ref) => null;

@Riverpod(keepAlive: true)
class PreferencesController extends _$PreferencesController {
  static const _themeKey = 'pref.theme';
  static const _localeKey = 'pref.locale';

  @override
  Preferences build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final theme = ThemeMode.values.asNameMap()[prefs?.getString(_themeKey)];
    final locale = prefs?.getString(_localeKey);
    return (
      themeMode: theme ?? ThemeMode.system,
      locale: locale == null ? null : Locale(locale),
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = (themeMode: mode, locale: state.locale);
    await ref.read(sharedPreferencesProvider)?.setString(_themeKey, mode.name);
  }

  /// `null` follows the device language.
  Future<void> setLocale(Locale? locale) async {
    state = (themeMode: state.themeMode, locale: locale);
    final prefs = ref.read(sharedPreferencesProvider);
    if (locale == null) {
      await prefs?.remove(_localeKey);
    } else {
      await prefs?.setString(_localeKey, locale.languageCode);
    }
  }
}
