import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/models/storage_mode.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

class _CountingSecureStorage extends Fake implements FlutterSecureStorage {
  final Map<String, String> data = {};
  int readCalls = 0;
  int writeCalls = 0;
  int deleteCalls = 0;
  Completer<void>? readGate;

  @override
  Future<String?> read({
    required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    readCalls++;
    if (readGate != null) await readGate!.future;
    return data[key];
  }

  @override
  Future<void> write({
    required String key, required String? value, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    writeCalls++;
    if (value != null) { data[key] = value; } else { data.remove(key); }
  }

  @override
  Future<void> delete({
    required String key, AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    deleteCalls++;
    data.remove(key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions, AndroidOptions? aOptions,
    LinuxOptions? lOptions, WebOptions? webOptions, AppleOptions? mOptions, WindowsOptions? wOptions,
  }) async {
    data.clear();
  }
}

void main() {
  late _CountingSecureStorage raw;
  late SecureStorageService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    raw = _CountingSecureStorage();
    service = SecureStorageService.withStorage(raw);
    SecureStorageService.setMockInstance(service);
  });

  tearDown(() => SecureStorageService.resetInstance());

  test('in-memory cache deduplicates concurrent cold reads and repeated API key reads', () async {
    raw.data['gemini_api_key'] = 'AIzaCached';
    raw.readGate = Completer<void>();

    final f1 = service.getGeminiApiKey();
    final f2 = service.getGeminiApiKey();
    final f3 = service.getGeminiApiKey();
    raw.readGate!.complete();

    final results = await Future.wait([f1, f2, f3]);
    expect(results, equals(['AIzaCached', 'AIzaCached', 'AIzaCached']));
    expect(raw.readCalls, equals(1));

    expect(await service.getGeminiApiKey(), equals('AIzaCached'));
    expect(raw.readCalls, equals(1));
  });

  test('write, delete, and deleteAll invalidate in-memory cache immediately', () async {
    await service.setGeminiApiKey('key-1');
    expect(await service.getGeminiApiKey(), equals('key-1'));
    expect(raw.readCalls, equals(0));

    await service.deleteGeminiApiKey();
    expect(await service.getGeminiApiKey(), isNull);
    expect(raw.readCalls, equals(0));

    await service.setGeminiApiKey('key-2');
    await service.deleteAll();
    expect(await service.getGeminiApiKey(), isNull);
    expect(raw.readCalls, equals(1));
  });

  test('non-secret prefs lazily migrate from Keystore to SharedPreferences while secrets stay in Keystore', () async {
    raw.data.addAll({
      'ai_inference_provider': 'openrouter',
      'gemini_selected_model': 'gemini-3.1-pro-preview',
      'gemini_thinking_level': 'LOW',
      'gemini_max_output_tokens': '4096',
      'has_completed_onboarding': 'true',
      'user_master_prompt': 'Deficit goal',
      'daily_goals_json': '{"calories":1800,"protein":130,"carbs":170,"fat":55}',
      'storage_mode': 'private',
      'gemini_api_key': 'secret-gemini',
      'usda_api_key': 'secret-usda',
    });

    expect(await service.getAiInferenceProvider(), equals(AiInferenceProvider.openRouter));
    expect(await service.getSelectedGeminiModel(), equals('gemini-3.1-pro-preview'));
    expect(await service.getThinkingLevel(), equals('LOW'));
    expect(await service.getMaxOutputTokens(), equals(4096));
    expect(await service.hasCompletedOnboarding(), isTrue);
    expect(await service.getMasterPrompt(), equals('Deficit goal'));
    expect((await service.getDailyGoals()).calories, equals(1800.0));
    expect(await service.getStorageMode(), equals(StorageMode.private));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('ai_inference_provider'), equals('openrouter'));
    expect(prefs.getString('gemini_selected_model'), equals('gemini-3.1-pro-preview'));
    expect(prefs.getString('gemini_thinking_level'), equals('LOW'));
    expect(prefs.getString('gemini_max_output_tokens'), equals('4096'));
    expect(prefs.getString('has_completed_onboarding'), equals('true'));
    expect(prefs.getString('user_master_prompt'), equals('Deficit goal'));
    expect(prefs.getString('storage_mode'), equals('private'));
    expect(prefs.getString('gemini_api_key'), isNull);
    expect(prefs.getString('usda_api_key'), isNull);

    // Updating non-secret prefs never writes to Keystore.
    final writesBefore = raw.writeCalls;
    await service.setSelectedGeminiModel('gemini-3.8-flash');
    await service.setDailyGoals(const DailyGoals(calories: 2100, protein: 150, carbs: 210, fat: 65));
    expect(raw.writeCalls, equals(writesBefore));
    expect(prefs.getString('gemini_selected_model'), equals('gemini-3.8-flash'));

    // Cold service restart reads migrated prefs from SharedPreferences with 0 Keystore reads.
    final readsBefore = raw.readCalls;
    final restarted = SecureStorageService.withStorage(raw);
    expect(await restarted.getSelectedGeminiModel(), equals('gemini-3.8-flash'));
    expect(await restarted.getThinkingLevel(), equals('LOW'));
    expect(raw.readCalls, equals(readsBefore));
  });
}
