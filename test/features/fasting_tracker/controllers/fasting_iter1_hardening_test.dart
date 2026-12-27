import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/core/errors/failures.dart';
import 'package:food_tracker/core/errors/result.dart';
import 'package:food_tracker/core/interfaces/fasting_dao_interface.dart';
import 'package:food_tracker/features/fasting_tracker/fasting_tracker.dart';

class _ControlledFastingDao implements IFastingDao {
  FastingLog? activeLog;
  Completer<FastingLog?>? activeFastCompleter;
  Completer<int>? updateCompleter;
  int insertCalls = 0;
  int updateCalls = 0;
  int activeQueries = 0;

  @override
  Future<int> insertFastingLog(FastingLog log) async {
    insertCalls++;
    if (log.isActive) activeLog = log;
    return 1;
  }

  @override
  Future<int> updateFastingLog(FastingLog log) async {
    updateCalls++;
    if (updateCompleter != null) {
      final result = await updateCompleter!.future;
      activeLog = log.isActive ? log : null;
      return result;
    }
    activeLog = log.isActive ? log : null;
    return 1;
  }

  @override
  Future<int> deleteFastingLog(String id) async => 1;

  @override
  Future<FastingLog?> getActiveFastingLog() async {
    activeQueries++;
    if (activeFastCompleter != null) return activeFastCompleter!.future;
    return activeLog;
  }

  @override
  Future<List<FastingLog>> getAllFastingLogs() async => activeLog != null ? [activeLog!] : [];

  @override
  Future<FastingLog?> getFastingLogById(String id) async => activeLog?.id == id ? activeLog : null;

  @override
  Future<List<FastingLog>> getRecentFastingLogs({int limit = 10}) async =>
      activeLog != null ? [activeLog!] : [];

  @override
  Future<Result<int, DatabaseFailure>> insertFastingLogResult(FastingLog log) async =>
      Result.ok(await insertFastingLog(log));

  @override
  Future<Result<FastingLog?, DatabaseFailure>> getActiveFastingLogResult() async =>
      Result.ok(await getActiveFastingLog());

  @override
  Future<Result<List<FastingLog>, DatabaseFailure>> getAllFastingLogsResult() async =>
      Result.ok(await getAllFastingLogs());
}

void main() {
  group('FastingLog.fromMap end_time Parsing', () {
    test('returns null endTime for null, blank, or malformed strings', () {
      final base = {'id': 'f1', 'start_time': '2026-10-01T08:00:00.000', 'target_hours': 16, 'is_active': 1};

      expect(FastingLog.fromMap({...base, 'end_time': null}).endTime, isNull);
      expect(FastingLog.fromMap({...base, 'end_time': ''}).endTime, isNull);
      expect(FastingLog.fromMap({...base, 'end_time': '   '}).endTime, isNull);
      expect(FastingLog.fromMap({...base, 'end_time': 'not-a-date'}).endTime, isNull);
    });

    test('parses valid ISO end_time accurately', () {
      final log = FastingLog.fromMap({
        'id': 'f2',
        'start_time': '2026-10-01T08:00:00.000',
        'end_time': '2026-10-02T00:00:00.000',
        'target_hours': 16,
        'is_active': 0,
      });

      expect(log.endTime, equals(DateTime(2026, 10, 2, 0, 0)));
      expect(log.isActive, isFalse);
    });
  });

  group('FastingTrackerController Lifecycle & Double-Tap Guards', () {
    test('dispose during loadActiveFast ignores completion without notifying or leaking', () async {
      final dao = _ControlledFastingDao()..activeFastCompleter = Completer<FastingLog?>();
      final controller = FastingTrackerController(fastingDao: dao);
      var notifications = 0;
      controller.addListener(() => notifications++);

      final loadFuture = controller.loadActiveFast();
      expect(notifications, equals(1));

      controller.dispose();
      dao.activeFastCompleter!.complete(
        FastingLog(id: 'late-fast', startTime: DateTime.now(), isActive: true),
      );
      await loadFuture;

      expect(notifications, equals(1));
      expect(controller.activeFast, isNull);
    });

    test('loadActiveFast, startFast, and stopActiveFast no-op after dispose', () async {
      final dao = _ControlledFastingDao();
      final controller = FastingTrackerController(fastingDao: dao);
      controller.dispose();

      await controller.loadActiveFast();
      final created = await controller.startFast(targetHours: 18);
      final stopped = await controller.stopActiveFast();

      expect(dao.activeQueries, equals(0));
      expect(dao.insertCalls, equals(0));
      expect(dao.updateCalls, equals(0));
      expect(created.targetHours, equals(18.0));
      expect(stopped, isNull);
    });

    test('stopActiveFast guards against concurrent double-tap calls', () async {
      final dao = _ControlledFastingDao()
        ..activeLog = FastingLog(id: 'active-1', startTime: DateTime.now(), isActive: true)
        ..updateCompleter = Completer<int>();
      final controller = FastingTrackerController(fastingDao: dao);
      await controller.loadActiveFast();

      final firstStop = controller.stopActiveFast();
      final secondStop = controller.stopActiveFast();
      expect(await secondStop, isNull);
      expect(dao.updateCalls, equals(1));

      dao.updateCompleter!.complete(1);
      final stopped = await firstStop;
      expect(stopped?.id, equals('active-1'));
      expect(stopped?.isActive, isFalse);
      expect(controller.isFastingActive, isFalse);
      controller.dispose();
    });
  });
}
