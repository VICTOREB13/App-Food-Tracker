import 'package:get_it/get_it.dart';

/// Global Service Locator instance backed by GetIt.
final GetIt getIt = GetIt.instance;

/// Resolves [T] from [getIt] when registered, falling back to [fallback]
/// so isolated unit tests that skip `setupServiceLocator()` keep working.
T resolveService<T extends Object>(T Function() fallback) {
  return getIt.isRegistered<T>() ? getIt<T>() : fallback();
}
