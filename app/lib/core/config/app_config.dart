import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppFlavor { dev, demo }

/// Build-time configuration, filled from `--dart-define-from-file=config/<flavor>.json`.
final class AppConfig {
  const AppConfig({required this.flavor, required this.apiBaseUrl});

  factory AppConfig.fromEnvironment({AppFlavor fallback = AppFlavor.dev}) {
    const flavorName = String.fromEnvironment('FLAVOR');
    const baseUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://10.0.2.2:5080',
    );
    final flavor =
        AppFlavor.values.where((f) => f.name == flavorName).firstOrNull ??
        fallback;
    return AppConfig(flavor: flavor, apiBaseUrl: baseUrl);
  }

  final AppFlavor flavor;
  final String apiBaseUrl;
}

/// Overridden in `bootstrap` so every layer reads the same configuration.
final appConfigProvider = Provider<AppConfig>(
  (ref) => throw UnimplementedError('appConfigProvider is set in bootstrap'),
);
