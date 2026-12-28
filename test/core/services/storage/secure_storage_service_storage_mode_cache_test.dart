import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/storage_mode.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

import '../../../support/fake_secure_storage.dart';

void main() {
  late FakeSecureStorage fakeStorage;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeStorage = FakeSecureStorage();
  });

  tearDown(() {
    SecureStorageService.resetInstance();
  });

  test('setStorageMode stores mode in SharedPreferences without writing to Keystore', () async {
    final service = SecureStorageService.withStorage(fakeStorage);

    await service.setStorageMode(StorageMode.private);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('storage_mode'), equals('private'));
    expect(prefs.getString('storage_mode_cache'), equals('private'));
    expect(fakeStorage.data.containsKey('storage_mode'), isFalse);
    expect(await service.getStorageMode(), equals(StorageMode.private));
  });

  test('getStorageMode preserves cached private mode when Keystore read times out', () async {
    SharedPreferences.setMockInitialValues({'storage_mode_cache': 'private'});
    final service = SecureStorageService.withStorage(
      fakeStorage,
      timeout: const Duration(milliseconds: 20),
    );
    fakeStorage.shouldHang = true;
    addTearDown(() => fakeStorage.shouldHang = false);

    expect(await service.getStorageMode(), equals(StorageMode.private));
  });

  test('getStorageMode returns cached private mode when Keystore returns null', () async {
    SharedPreferences.setMockInitialValues({'storage_mode_cache': 'private'});
    final service = SecureStorageService.withStorage(fakeStorage);

    expect(await service.getStorageMode(), equals(StorageMode.private));
  });

  test('successful getStorageMode lazily migrates legacy Keystore value into SharedPreferences', () async {
    fakeStorage.data['storage_mode'] = 'private';
    final service = SecureStorageService.withStorage(fakeStorage);

    expect(await service.getStorageMode(), equals(StorageMode.private));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('storage_mode'), equals('private'));
  });

  test('getStorageMode defaults to public when neither Keystore nor cache has a value', () async {
    final service = SecureStorageService.withStorage(fakeStorage);

    expect(await service.getStorageMode(), equals(StorageMode.public));
  });
}
