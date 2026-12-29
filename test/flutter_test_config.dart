import 'dart:async';
import 'dart:io';

import 'package:alchemist/alchemist.dart';
import 'package:food_tracker/core/services/theme/app_theme_data.dart';

/// Global test configuration enabling deterministic Alchemist golden tests.
/// Platform-specific readable goldens are generated locally and disabled on CI.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final isRunningInCi =
      Platform.environment['CI']?.toLowerCase() == 'true';

  return AlchemistConfig.runWithConfig(
    config: AlchemistConfig(
      theme: AppTheme.lightTheme,
      ciGoldensConfig: const CiGoldensConfig(
        enabled: true,
      ),
      platformGoldensConfig: PlatformGoldensConfig(
        enabled: !isRunningInCi,
      ),
    ),
    run: testMain,
  );
}
