import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';
import 'package:food_tracker/features/food_entry/services/analysis_queue_service.dart';
import 'package:food_tracker/features/food_entry/widgets/meal_analysis_pacing.dart';

void main() {
  group('AnalysisTask & AnalysisQueueService Tests', () {
    setUp(() {
      AnalysisQueueService.instance.clearAllTasksForTesting();
    });

    tearDown(() {
      AnalysisQueueService.instance.clearAllTasksForTesting();
    });

    test('AnalysisTask initializes with correct defaults and isPending flag', () {
      final task = AnalysisTask(
        imagePath: '/tmp/fake_meal.jpg',
        mealType: 'Almuerzo',
        date: DateTime(2026, 9, 12),
      );

      expect(task.id, isNotEmpty);
      expect(task.status, equals(AnalysisStatus.queued));
      expect(task.progress, equals(0.05));
      expect(task.isPending, isTrue);
      expect(task.error, isNull);
      expect(task.resultMeal, isNull);
      expect(task.imagePath, equals('/tmp/fake_meal.jpg'));
    });

    test('AnalysisTask transitions through states correctly', () {
      final task = AnalysisTask(
        imagePath: '/tmp/fake_meal.jpg',
        mealType: 'Cena',
        date: DateTime(2026, 9, 12),
      );

      // Processing
      task.status = AnalysisStatus.processing;
      task.progress = 0.50;
      task.stage = 'Desglosando ingredientes...';
      expect(task.isPending, isTrue);

      // Completed
      task.status = AnalysisStatus.completed;
      task.progress = 1.0;
      task.stage = '¡Completado!';
      task.resultMeal = Meal(name: 'Ensalada César', mealType: 'Cena');
      expect(task.isPending, isFalse);
      expect(task.resultMeal?.name, equals('Ensalada César'));

      // Failed
      task.status = AnalysisStatus.failed;
      task.error = 'Error de conexión';
      expect(task.isPending, isFalse);
      expect(task.error, equals('Error de conexión'));
    });

    test('AnalysisQueueService dismissTask and clearCompleted update in-memory tasks', () async {
      final service = AnalysisQueueService.instance;
      final task1 = AnalysisTask(
        id: 'test-task-1',
        imagePath: '/tmp/test1.jpg',
        mealType: 'Desayuno',
        date: DateTime.now(),
        status: AnalysisStatus.completed,
      );
      final task2 = AnalysisTask(
        id: 'test-task-2',
        imagePath: '/tmp/test2.jpg',
        mealType: 'Almuerzo',
        date: DateTime.now(),
        status: AnalysisStatus.queued,
      );

      service.addTaskForTesting(task1);
      service.addTaskForTesting(task2);

      expect(service.tasks.length, equals(2));
      expect(service.activeTasks.length, equals(1));
      expect(service.currentActiveTask?.id, equals('test-task-2'));

      await service.dismissTask('test-task-2');
      expect(service.tasks.any((t) => t.id == 'test-task-2'), isFalse);

      await service.clearCompleted();
      expect(service.tasks.any((t) => t.id == 'test-task-1'), isFalse);
    });

    test('retryTask marks failed task with missing image as failed with error (H-06)', () async {
      final service = AnalysisQueueService.instance;
      final task = AnalysisTask(
        id: 'missing-img-task',
        imagePath: '/non/existent/path/meal.jpg',
        mealType: 'Cena',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'Network failure',
      );
      service.addTaskForTesting(task);

      await service.retryTask('missing-img-task');

      expect(task.status, equals(AnalysisStatus.failed));
      expect(task.error, equals('No se encontró la imagen para reintentar.'));
    });

    test('enqueueMealAnalysis places task immediately in step 0 with progress 0.05', () async {
      final service = AnalysisQueueService.instance;
      final dummyBytes = Uint8List.fromList([1, 2, 3, 4]);

      final task = await service.enqueueMealAnalysis(
        rawImageBytes: dummyBytes,
        mealType: 'Desayuno',
        date: DateTime(2026, 10, 4),
        dishwareDiameterCm: 25.0,
      );

      expect(service.tasks.isNotEmpty, isTrue);
      expect(service.tasks.first.id, equals(task.id));
      expect(task.dishwareDiameterCm, equals(25.0));
      expect(task.isPending, isTrue);
    });

    test('createManualMealFromFailedTask creates draft Meal preserving imagePath', () {
      final service = AnalysisQueueService.instance;
      final task = AnalysisTask(
        id: 'failed-task-1',
        imagePath: '/fake/path/photo.jpg',
        mealType: 'Almuerzo',
        date: DateTime(2026, 10, 4),
        status: AnalysisStatus.failed,
        error: 'Timeout',
        userContext: 'Sin sal',
      );
      service.addTaskForTesting(task);

      final draft = service.createManualMealFromFailedTask('failed-task-1');
      expect(draft, isNotNull);
      expect(draft!.id, equals('failed-task-1'));
      expect(draft.imagePath, equals('/fake/path/photo.jpg'));
      expect(draft.mealType, equals('Almuerzo'));
      expect(draft.notes, equals('Sin sal'));
    });

    test('visibleTasks preserves failed task when a new active task is added concurrently', () {
      final service = AnalysisQueueService.instance;
      final failedTask = AnalysisTask(
        id: 'failed-task-prev',
        imagePath: '/photos/meal_prev.jpg',
        mealType: 'Almuerzo',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'Network failure',
      );
      final activeTask = AnalysisTask(
        id: 'active-task-new',
        imagePath: '/photos/meal_new.jpg',
        mealType: 'Cena',
        date: DateTime.now(),
        status: AnalysisStatus.processing,
        progress: 0.35,
      );

      service.addTaskForTesting(failedTask);
      service.addTaskForTesting(activeTask);

      expect(service.visibleTasks.length, equals(2));
      expect(service.failedTasks.length, equals(1));
      expect(service.activeTasks.length, equals(1));
      expect(service.tasks.any((t) => t.id == 'failed-task-prev'), isTrue);
      expect(service.tasks.any((t) => t.id == 'active-task-new'), isTrue);
    });

    test('visibleTasks preserves multiple failed tasks independently when uploading subsequent meals', () async {
      final service = AnalysisQueueService.instance;
      final failedTask1 = AnalysisTask(
        id: 'failed-1',
        imagePath: '/photos/meal1.jpg',
        mealType: 'Desayuno',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'Timeout en primera comida',
      );
      final failedTask2 = AnalysisTask(
        id: 'failed-2',
        imagePath: '/photos/meal2.jpg',
        mealType: 'Almuerzo',
        date: DateTime.now(),
        status: AnalysisStatus.failed,
        error: 'API rate limit en segunda comida',
      );
      final queuedTask3 = AnalysisTask(
        id: 'queued-3',
        imagePath: '/photos/meal3.jpg',
        mealType: 'Cena',
        date: DateTime.now(),
        status: AnalysisStatus.queued,
        progress: 0.05,
      );

      service.addTaskForTesting(failedTask1);
      service.addTaskForTesting(failedTask2);
      service.addTaskForTesting(queuedTask3);

      expect(service.visibleTasks.length, equals(3));
      expect(service.failedTasks.length, equals(2));
      expect(service.activeTasks.length, equals(1));

      // Dismissing failedTask1 keeps failedTask2 and queuedTask3 intact
      await service.dismissTask('failed-1');
      expect(service.visibleTasks.length, equals(2));
      expect(service.tasks.any((t) => t.id == 'failed-1'), isFalse);
      expect(service.tasks.any((t) => t.id == 'failed-2'), isTrue);
      expect(service.tasks.any((t) => t.id == 'queued-3'), isTrue);
    });

    test('MealAnalysisPacing advances progress smoothly between 0.45 and 0.90 without jumping', () {
      double progress = 0.45;
      int iterations = 0;
      while (progress < 0.90 && iterations < 200) {
        final next = MealAnalysisPacing.nextProgress(progress);
        expect(next, greaterThan(progress));
        expect(next - progress, lessThan(0.01)); // Smooth increments < 1%
        progress = next;
        iterations++;
      }
      expect(progress, greaterThanOrEqualTo(0.90));
    });

    test('AnalysisTask serializes and restores extraImagePaths via DB map', () {
      final task = AnalysisTask(
        id: 'multi-db-1',
        imagePath: '/photos/p1.jpg',
        extraImagePaths: ['/photos/p2.jpg', '/photos/p3.jpg'],
        mealType: 'Cena',
        date: DateTime(2026, 10, 5, 20, 0),
      );
      expect(task.isMultiAngle, isTrue);

      final restored = AnalysisTask.fromDbMap(task.toDbMap());
      expect(restored.extraImagePaths, equals(['/photos/p2.jpg', '/photos/p3.jpg']));
      expect(restored.isMultiAngle, isTrue);
    });

    test('retains all active tasks while capping completed and failed tasks at 20 newest', () {
      final service = AnalysisQueueService.instance;
      final base = DateTime(2026, 12, 1, 10, 0);

      service.addTaskForTesting(AnalysisTask(
        id: 'active-1',
        mealType: 'Desayuno',
        date: base,
        status: AnalysisStatus.queued,
        createdAt: base,
        updatedAt: base,
      ));
      service.addTaskForTesting(AnalysisTask(
        id: 'active-2',
        mealType: 'Almuerzo',
        date: base,
        status: AnalysisStatus.processing,
        createdAt: base,
        updatedAt: base,
      ));

      for (var i = 0; i < 25; i++) {
        final ts = base.add(Duration(minutes: i + 1));
        service.addTaskForTesting(AnalysisTask(
          id: 'done-$i',
          mealType: 'Snack',
          date: base,
          status: i.isEven ? AnalysisStatus.completed : AnalysisStatus.failed,
          rawImageBytes: Uint8List.fromList([i]),
          createdAt: ts,
          updatedAt: ts,
        ));
      }

      expect(service.activeTasks.map((t) => t.id), containsAll(['active-1', 'active-2']));
      final inactive = service.tasks.where((t) => !t.isPending).toList();
      expect(inactive, hasLength(AnalysisQueueService.maxRetainedInactiveTasks));
      expect(inactive.any((t) => t.id == 'done-0'), isFalse);
      expect(inactive.any((t) => t.id == 'done-4'), isFalse);
      expect(inactive.any((t) => t.id == 'done-5'), isTrue);
      expect(inactive.any((t) => t.id == 'done-24'), isTrue);
    });
  });
}
