import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory [FlutterSecureStorage] fake shared across unit and controller tests.
class FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
  bool shouldThrow = false;
  bool shouldHang = false;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions,
    WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    if (shouldThrow) throw Exception('Simulated storage failure');
    if (shouldHang) return Completer<String?>().future;
    return data[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions,
    WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    if (shouldThrow) throw Exception('Simulated storage failure');
    if (value != null) {
      data[key] = value;
    } else {
      data.remove(key);
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions,
    WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    if (shouldThrow) throw Exception('Simulated storage failure');
    data.remove(key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions, AndroidOptions? aOptions, LinuxOptions? lOptions,
    WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    if (shouldThrow) throw Exception('Simulated storage failure');
    data.clear();
  }
}
