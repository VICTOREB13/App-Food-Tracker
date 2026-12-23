import 'dart:convert';
import 'dart:typed_data';
import 'package:uuid/uuid.dart';
import 'package:food_tracker/core/interfaces/decision_gate_service_interface.dart';
import 'package:food_tracker/features/food_entry/models/meal.dart';

enum AnalysisStatus { queued, processing, waitingConfirmation, completed, failed }

/// Task model representing an image analysis unit in the background queue.
class AnalysisTask {
  final String id;
  String imagePath;
  List<String> extraImagePaths;
  Uint8List? rawImageBytes;
  List<Uint8List>? extraFrameBytes;
  double? dishwareDiameterCm;
  double? dishDepthCm;
  String? dishShape;
  final String mealType;
  final DateTime date;
  final String? userContext;
  AnalysisStatus status;
  double progress;
  String stage;
  String? error;
  Meal? resultMeal;
  final DateTime createdAt;
  bool forceAnalyze;
  bool isPartial;
  DecisionGateResult? decisionResult;

  AnalysisTask({
    String? id,
    this.imagePath = '',
    List<String> extraImagePaths = const [],
    this.rawImageBytes,
    this.extraFrameBytes,
    this.dishwareDiameterCm,
    this.dishDepthCm,
    this.dishShape,
    required this.mealType,
    required this.date,
    this.userContext,
    this.status = AnalysisStatus.queued,
    this.progress = 0.05,
    this.stage = 'Optimizando foto...',
    this.error,
    this.resultMeal,
    DateTime? createdAt,
    this.forceAnalyze = false,
    this.isPartial = false,
    this.decisionResult,
  })  : id = id ?? const Uuid().v4(),
        extraImagePaths = List<String>.from(extraImagePaths),
        createdAt = createdAt ?? DateTime.now();

  bool get isPending =>
      status == AnalysisStatus.queued ||
      status == AnalysisStatus.processing ||
      status == AnalysisStatus.waitingConfirmation;

  bool get isWaitingConfirmation => status == AnalysisStatus.waitingConfirmation;

  bool get isMultiAngle =>
      (extraFrameBytes != null && extraFrameBytes!.isNotEmpty) ||
      extraImagePaths.isNotEmpty;

  static List<String> _decodeExtraPaths(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return const [];
    try {
      final decoded = json.decode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'image_path': imagePath,
        'extra_image_paths':
            extraImagePaths.isEmpty ? null : json.encode(extraImagePaths),
        'meal_type': mealType,
        'date': date.toIso8601String(),
        'status': status.name,
        'progress': progress,
        'stage': stage,
        'error': error,
        'result_meal_id': resultMeal?.id,
        'created_at': createdAt.toIso8601String(),
      };

  factory AnalysisTask.fromDbMap(Map<String, dynamic> r, {Meal? resultMeal}) {
    final status = AnalysisStatus.values.firstWhere(
      (s) => s.name == (r['status'] as String? ?? ''),
      orElse: () => AnalysisStatus.failed,
    );
    return AnalysisTask(
      id: r['id'] as String,
      imagePath: r['image_path'] as String? ?? '',
      extraImagePaths: _decodeExtraPaths(r['extra_image_paths']),
      mealType: r['meal_type'] as String,
      date: DateTime.tryParse(r['date'] as String? ?? '') ?? DateTime.now(),
      status: status,
      progress: (r['progress'] as num?)?.toDouble() ?? 0.0,
      stage: r['stage'] as String? ?? '',
      error: r['error'] as String?,
      resultMeal: resultMeal,
      createdAt: DateTime.tryParse(r['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
