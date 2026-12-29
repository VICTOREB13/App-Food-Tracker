import 'package:food_tracker/core/domain/calibrated_dishware.dart';
import 'package:food_tracker/core/domain/fasting_log.dart';
import 'package:food_tracker/core/domain/meal_template.dart';
import 'package:food_tracker/core/interfaces/daos_interfaces.dart';

/// Thin [IDatabasePort] delegations for dishware, meal templates, and fasting logs.
mixin DatabaseServiceSecondaryDaosMixin {
  IDishwareDao get dishwareDao;
  IMealTemplateDao get mealTemplateDao;
  IFastingDao get fastingDao;

  Future<int> insertDishware(CalibratedDishware dishware) =>
      dishwareDao.insertDishware(dishware);
  Future<List<CalibratedDishware>> getDishwareList() =>
      dishwareDao.getAllDishware();
  Future<CalibratedDishware?> getDefaultDishware() =>
      dishwareDao.getDefaultDishware();
  Future<int> setDefaultDishware(String id) async {
    await dishwareDao.setDefaultDishware(id);
    return 1;
  }
  Future<int> deleteDishware(String id) => dishwareDao.deleteDishware(id);

  Future<int> saveMealTemplate(MealTemplate template) =>
      mealTemplateDao.insertTemplate(template);
  Future<List<MealTemplate>> getMealTemplates({String? mealType}) =>
      mealType != null
          ? mealTemplateDao.getTemplatesByMealType(mealType)
          : mealTemplateDao.getAllTemplates();
  Future<int> deleteMealTemplate(String id) =>
      mealTemplateDao.deleteTemplate(id);

  Future<int> startFast(DateTime startTime, {int targetHours = 16}) =>
      fastingDao.insertFastingLog(
        FastingLog(
          startTime: startTime,
          targetHours: targetHours.toDouble(),
          isActive: true,
        ),
      );
  Future<int> stopActiveFast(DateTime endTime, {String? notes}) async {
    final active = await fastingDao.getActiveFastingLog();
    if (active == null) return 0;
    final updated = active.copyWith(
      endTime: endTime,
      isActive: false,
      notes: notes ?? active.notes,
    );
    return fastingDao.updateFastingLog(updated);
  }
  Future<FastingLog?> getActiveFast() => fastingDao.getActiveFastingLog();
  Future<List<FastingLog>> getFastingHistory({int limit = 50}) =>
      fastingDao.getRecentFastingLogs(limit: limit);
}
