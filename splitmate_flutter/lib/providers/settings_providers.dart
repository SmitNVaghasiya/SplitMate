// App-level preferences (theme mode, currency symbol) kept in SharedPreferences.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/format.dart' as fmt;

/// Overridden in main() with the loaded instance. Null (tests that don't care)
/// means settings work in memory only.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

const currencySymbols = ['₹', r'$', '€', '£'];

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    final name = ref.watch(sharedPreferencesProvider)?.getString(_key);
    return ThemeMode.values.firstWhere((m) => m.name == name, orElse: () => ThemeMode.system);
  }

  void set(ThemeMode mode) {
    state = mode;
    ref.read(sharedPreferencesProvider)?.setString(_key, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class CurrencySymbolNotifier extends Notifier<String> {
  static const _key = 'currency_symbol';

  @override
  String build() {
    final saved = ref.watch(sharedPreferencesProvider)?.getString(_key);
    final symbol = currencySymbols.contains(saved) ? saved! : currencySymbols.first;
    fmt.currencySymbol = symbol;
    return symbol;
  }

  void set(String symbol) {
    state = symbol;
    fmt.currencySymbol = symbol;
    ref.read(sharedPreferencesProvider)?.setString(_key, symbol);
  }
}

final currencySymbolProvider = NotifierProvider<CurrencySymbolNotifier, String>(CurrencySymbolNotifier.new);
