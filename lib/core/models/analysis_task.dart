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
  DateTime updatedAt;
  bool forceAnalyze;
  bool isPartial;
  DecisionGateResult? decisionResult;
  int retryCount;
  String? errorCode;
  String? imageDhash;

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
    DateTime? updatedAt,
    this.forceAnalyze = false,
    this.isPartial = false,
    this.decisionResult,
    this.retryCount = 0,
    this.errorCode,
    this.imageDhash,
  })  : id = id ?? const Uuid().v4(),
        extraImagePaths = List<String>.from(extraImagePaths),
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? createdAt ?? DateTime.now();

  bool get isPending =>
      status == AnalysisStatus.queued ||
      status == AnalysisStatus.processing ||
      status == AnalysisStatus.waitingConfirmation;

  bool get isWaitingConfirmation => status == AnalysisStatus.waitingConfirmation;

  bool get isMultiAngle =>
      (extraFrameBytes != null && extraFrameBytes!.isNotEmpty) ||
      extraImagePaths.isNotEmpty;

  static bool _asBool(Object? raw) {
    if (raw == true) return true;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final lower = raw.toLowerCase().trim();
      return lower == 'true' || lower == '1';
    }
    return false;
  }

  static double? _asDouble(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }

  static int _asInt(Object? raw) {
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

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

  static DecisionGateResult? _decodeDecisionResult(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    try {
      final dynamic decoded = json.decode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final base = DecisionGateResult.fromJson(decoded);
      final failOpen = _asBool(decoded['fail_open'] ?? decoded['failOpen']);
      final reasonRaw = decoded['reason']?.toString();
      final reason =
          (reasonRaw == null || reasonRaw.isEmpty) ? null : reasonRaw;
      final confidence = _asDouble(decoded['confidence']);
      if (!failOpen && reason == null && confidence == null) return base;
      return DecisionGateResult(
        isFood: base.isFood,
        imageQuality: base.imageQuality,
        dishComplexity: base.dishComplexity,
        mealCategory: base.mealCategory,
        failOpen: failOpen,
        reason: reason,
        confidence: confidence,
      );
    } catch (_) {
      return null;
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
        'user_context': userContext,
        'dishware_diameter_cm': dishwareDiameterCm,
        'dish_depth_cm': dishDepthCm,
        'dish_shape': dishShape,
        'force_analyze': forceAnalyze ? 1 : 0,
        'decision_result_json': decisionResult == null
            ? null
            : json.encode(decisionResult!.toJson()),
        'is_partial': isPartial ? 1 : 0,
        'retry_count': retryCount,
        'error_code': errorCode,
        'updated_at': updatedAt.toIso8601String(),
      };

  factory AnalysisTask.fromDbMap(Map<String, dynamic> r, {Meal? resultMeal}) {
    final status = AnalysisStatus.values.firstWhere(
      (s) => s.name == (r['status'] as String? ?? ''),
      orElse: () => AnalysisStatus.failed,
    );
    final createdAt =
        DateTime.tryParse(r['created_at'] as String? ?? '') ?? DateTime.now();
    return AnalysisTask(
      id: r['id'] as String,
      imagePath: r['image_path'] as String? ?? '',
      extraImagePaths: _decodeExtraPaths(r['extra_image_paths']),
      mealType: r['meal_type'] as String,
      date: DateTime.tryParse(r['date'] as String? ?? '') ?? DateTime.now(),
      userContext: r['user_context']?.toString(),
      dishwareDiameterCm: _asDouble(r['dishware_diameter_cm']),
      dishDepthCm: _asDouble(r['dish_depth_cm']),
      dishShape: r['dish_shape']?.toString(),
      status: status,
      progress: (r['progress'] as num?)?.toDouble() ?? 0.0,
      stage: r['stage'] as String? ?? '',
      error: r['error'] as String?,
      errorCode: r['error_code']?.toString(),
      retryCount: _asInt(r['retry_count']),
      decisionResult: _decodeDecisionResult(r['decision_result_json']),
      forceAnalyze: _asBool(r['force_analyze']),
      isPartial: _asBool(r['is_partial']),
      resultMeal: resultMeal,
      createdAt: createdAt,
      updatedAt:
          DateTime.tryParse(r['updated_at'] as String? ?? '') ?? createdAt,
    );
  }
}
