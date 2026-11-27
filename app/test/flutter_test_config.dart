import 'dart:async';

import 'package:alchemist/alchemist.dart';
import 'package:field_sales/core/theme/app_theme.dart';

/// Only "CI goldens": text renders as blocks, so the images are identical
/// on Windows, macOS and Linux runners. Platform goldens would differ per
/// OS font rendering and fail on CI.
Future<void> testExecutable(FutureOr<void> Function() testMain) =>
    AlchemistConfig.runWithConfig(
      config: AlchemistConfig(
        theme: AppTheme.light(),
        platformGoldensConfig: const PlatformGoldensConfig(enabled: false),
      ),
      run: () async => testMain(),
    );
