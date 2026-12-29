import 'package:uuid/uuid.dart';

/// Immutable model representing a persisted meal photo angle in `meal_images`.
class MealImage {
  final String id;
  final String mealId;
  final String imagePath;
  final int sortOrder;
  final String? angleLabel;
  final DateTime createdAt;

  MealImage({
    String? id,
    required this.mealId,
    required this.imagePath,
    this.sortOrder = 0,
    this.angleLabel,
    DateTime? createdAt,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toSqliteMap() => {
        'id': id,
        'meal_id': mealId,
        'image_path': imagePath,
        'sort_order': sortOrder,
        'angle_label': angleLabel,
        'created_at': createdAt.toIso8601String(),
      };

  factory MealImage.fromSqliteMap(Map<String, dynamic> map) => MealImage(
        id: map['id']?.toString(),
        mealId: map['meal_id']?.toString() ?? '',
        imagePath: map['image_path']?.toString() ?? '',
        sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
        angleLabel: map['angle_label']?.toString(),
        createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );
}
