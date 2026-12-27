import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';
import 'package:food_tracker/core/models/ai_inference_provider.dart';
import 'package:food_tracker/core/models/daily_goals.dart';
import 'package:food_tracker/core/models/storage_mode.dart';
import 'package:food_tracker/core/ports/database_port.dart';
import 'package:food_tracker/core/ports/secure_storage_port.dart';
import 'package:food_tracker/features/biometrics_weight/biometrics_weight.controller.dart';
import 'package:food_tracker/features/biometrics_weight/models/weight_log.dart';
import 'package:food_tracker/features/biometrics_weight/services/metabolic_prompt_generator.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.controller.dart';
import 'package:food_tracker/features/fasting_tracker/models/fasting_log.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/pantry_inventory/pantry_inventory.controller.dart';
import 'package:food_tracker/features/settings_profile/models/user_profile.dart';
import 'package:food_tracker/features/settings_profile/settings_profile.controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeStoragePort extends Fake implements ISecureStoragePort {
  @override Future<StorageMode> getStorageMode() async => StorageMode.public;
  @override Future<String?> getGeminiApiKey() async => null;
  @override Future<String?> getSelectedGeminiModel() async => null;
  @override Future<String?> getUsdaApiKey() async => null;
  @override Future<DailyGoals> getDailyGoals() async => const DailyGoals();
  @override Future<AiInferenceProvider> getAiInferenceProvider() async => AiInferenceProvider.gemini;
  @override Future<String?> getApiKeyForProvider(AiInferenceProvider p) async => null;
  @override Future<String?> getModelForProvider(AiInferenceProvider p) async => null;
}

class _FakeDbPort extends Fake implements IDatabasePort {
  @override Future<Map<String, dynamic>> getDatabaseStats() async => const {'meals_count': 0};
}

class _FakeUserProfileDao extends Fake implements IUserProfileDao {
  Future<UserProfile?> Function()? onGet;
  UserProfile? saved;

  @override
  Future<UserProfile?> getUserProfile() async => onGet != null ? onGet!() : saved;

  @override
  Future<int> saveUserProfile(UserProfile profile) async {
    saved = profile;
    return 1;
  }
}

class _FakeWeightDao extends Fake implements IWeightLogDao {
  Future<List<WeightLog>> Function(int days)? onLastDays;
  @override Future<List<WeightLog>> getWeightLogsLastDays(int days) async => onLastDays!(days);
  @override Future<List<WeightLog>> getAllWeightLogs() async => const [];
  @override Future<WeightLog?> getLatestWeightLog() async => null;
}

class _FakePantryDao extends Fake implements IPantryDao {
  Future<List<PantryItem>> Function()? onGet;
  @override Future<List<PantryItem>> getPantryItems({String? query, String? category, bool? onlyFavorites}) async => onGet!();
}

class _FakeFastingDao extends Fake implements IFastingDao {
  Future<FastingLog?> Function()? onGet;
  @override Future<FastingLog?> getActiveFastingLog() async => onGet!();
}

UserProfile _sampleProfile({String gender = 'female'}) => UserProfile(
  name: 'Ana',
  age: 30,
  gender: gender,
  height: 165,
  weight: 60,
  activityLevel: 'moderate',
  bodyGoal: 'fat_loss',
  bmr: 1320.3,
  tdee: 2046.5,
  targetCalories: 1546.5,
  targetProtein: 120,
  targetCarbs: 150,
  targetFat: 48,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Gender normalization & BMR parity', () {
    test('UserProfile sanitizes female aliases including single-letter f', () {
      expect(_sampleProfile(gender: 'f').gender, equals('female'));
      expect(_sampleProfile(gender: 'F').gender, equals('female'));
      expect(_sampleProfile(gender: 'Mujer').gender, equals('female'));
      expect(_sampleProfile(gender: 'Femenino').gender, equals('female'));
      expect(_sampleProfile(gender: 'male').gender, equals('male'));
    });

    test('BiometricsWeightController computes identical female BMR across aliases', () async {
      final weightDao = _FakeWeightDao()..onLastDays = (_) async => const [];
      final femaleDao = _FakeUserProfileDao()..saved = _sampleProfile(gender: 'f');
      final maleDao = _FakeUserProfileDao()..saved = _sampleProfile(gender: 'male');

      final fCtrl = BiometricsWeightController(weightLogDao: weightDao, userProfileDao: femaleDao);
      final mCtrl = BiometricsWeightController(weightLogDao: weightDao, userProfileDao: maleDao);
      await fCtrl.loadWeightLogs(days: 7);
      await mCtrl.loadWeightLogs(days: 7);

      expect(fCtrl.bmr, equals(1320.3));
      expect((mCtrl.bmr! - fCtrl.bmr!).round(), equals(166));
      expect(MetabolicPromptGenerator.generate(_sampleProfile(gender: 'mujer')), contains('Femenino'));
    });
  });

  group('Controller safe init & monotonic async race guards', () {
    test('SettingsProfileController.init catches profile DAO failure safely', () async {
      final profileDao = _FakeUserProfileDao()..onGet = () async => throw StateError('sqlite transient');
      final ctrl = SettingsProfileController(
        secureStoragePort: _FakeStoragePort(),
        databasePort: _FakeDbPort(),
        userProfileDao: profileDao,
      );

      await ctrl.init();
      expect(ctrl.profile, isNull);
      expect(ctrl.isLoading, isFalse);
    });

    test('SettingsProfileController ignores stale concurrent loadProfile response', () async {
      final first = Completer<UserProfile?>();
      final second = Completer<UserProfile?>();
      var call = 0;
      final profileDao = _FakeUserProfileDao()..onGet = () => (++call == 1 ? first.future : second.future);
      final ctrl = SettingsProfileController(
        secureStoragePort: _FakeStoragePort(),
        databasePort: _FakeDbPort(),
        userProfileDao: profileDao,
      );

      final f1 = ctrl.loadProfile();
      final f2 = ctrl.loadProfile();
      second.complete(_sampleProfile(gender: 'female').copyWith(name: 'Fresh'));
      await f2;
      first.complete(_sampleProfile(gender: 'male').copyWith(name: 'Stale'));
      await f1;

      expect(ctrl.profile?.name, equals('Fresh'));
    });

    test('Biometrics, Pantry, and Fasting controllers discard stale responses', () async {
      final w1 = Completer<List<WeightLog>>();
      final w2 = Completer<List<WeightLog>>();
      var wCall = 0;
      final wCtrl = BiometricsWeightController(
        weightLogDao: _FakeWeightDao()..onLastDays = (_) => (++wCall == 1 ? w1.future : w2.future),
        userProfileDao: _FakeUserProfileDao(),
      );
      final wf1 = wCtrl.loadWeightLogs(days: 7);
      final wf2 = wCtrl.loadWeightLogs(days: 30);
      w2.complete([WeightLog(id: 'fresh', weight: 71.0, date: DateTime(2026, 12, 2))]);
      await wf2;
      w1.complete([WeightLog(id: 'stale', weight: 99.0, date: DateTime(2026, 12, 1))]);
      await wf1;
      expect(wCtrl.weightLogs.single.id, equals('fresh'));

      final p1 = Completer<List<PantryItem>>();
      final p2 = Completer<List<PantryItem>>();
      var pCall = 0;
      final pCtrl = PantryInventoryController(
        pantryDao: _FakePantryDao()..onGet = () => (++pCall == 1 ? p1.future : p2.future),
      );
      final pf1 = pCtrl.loadItems();
      final pf2 = pCtrl.loadItems();
      p2.complete([PantryItem(id: 'p_fresh', name: 'Avena', calories: 380, protein: 13, carbs: 67, fat: 7)]);
      await pf2;
      p1.complete([PantryItem(id: 'p_stale', name: 'Stale', calories: 100, protein: 1, carbs: 1, fat: 1)]);
      await pf1;
      expect(pCtrl.items.single.id, equals('p_fresh'));

      final fa1 = Completer<FastingLog?>();
      final fa2 = Completer<FastingLog?>();
      var faCall = 0;
      final faCtrl = FastingTrackerController(
        fastingDao: _FakeFastingDao()..onGet = () => (++faCall == 1 ? fa1.future : fa2.future),
      );
      addTearDown(faCtrl.dispose);
      final ff1 = faCtrl.loadActiveFast();
      final ff2 = faCtrl.loadActiveFast();
      fa2.complete(null);
      await ff2;
      fa1.complete(FastingLog(id: 'f_stale', startTime: DateTime(2026, 12, 1), targetHours: 16, isActive: true));
      await ff1;
      expect(faCtrl.activeFast, isNull);
    });
  });
}
