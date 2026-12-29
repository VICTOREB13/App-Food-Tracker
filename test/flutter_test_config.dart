import 'dart:async';
import 'dart:io';

import 'package:alchemist/alchemist.dart';
import 'package:food_tracker/core/services/theme/app_theme_data.dart';

/// Global test configuration enabling deterministic Alchemist golden tests.
/// CI goldens allow a small cross-platform rasterizer tolerance (Windows <-> Linux).
/// Platform-specific readable goldens are opt-in via ALCHEMIST_PLATFORM_GOLDENS=true.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final isRunningInCi =
      Platform.environment['CI']?.toLowerCase() == 'true';
  final enablePlatformGoldens = !isRunningInCi &&
      Platform.environment['ALCHEMIST_PLATFORM_GOLDENS']?.toLowerCase() == 'true';

  return AlchemistConfig.runWithConfig(
    config: AlchemistConfig(
      theme: AppTheme.lightTheme,
      ciGoldensConfig: const CiGoldensConfig(
        enabled: true,
        diffThreshold: 0.015,
      ),
      platformGoldensConfig: PlatformGoldensConfig(
        enabled: enablePlatformGoldens,
      ),
    ),
    run: testMain,
  );
}
