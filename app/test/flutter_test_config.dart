import 'dart:async';

import 'package:alchemist/alchemist.dart';
import 'package:field_sales/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Only "CI goldens": text renders as blocks, so the images match across
/// Windows, macOS and Linux runners. Icon and border anti-aliasing still
/// differs slightly between rasterisers, hence a small pixel tolerance.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (goldenFileComparator case final LocalFileComparator local) {
    goldenFileComparator = _TolerantComparator(local.basedir, 0.01);
  }
  return AlchemistConfig.runWithConfig(
    config: AlchemistConfig(
      theme: AppTheme.light(),
      platformGoldensConfig: const PlatformGoldensConfig(enabled: false),
    ),
    run: () async => testMain(),
  );
}

final class _TolerantComparator extends LocalFileComparator {
  _TolerantComparator(Uri basedir, this.tolerance)
    : super(basedir.resolve('flutter_test_config.dart'));

  final double tolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
