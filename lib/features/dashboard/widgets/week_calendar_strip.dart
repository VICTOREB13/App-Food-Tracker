import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

class WeekCalendarStrip extends StatelessWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;

  const WeekCalendarStrip({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
  });

  List<DateTime> _getWeekDays() {
    final clean = DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
    final monday = DateTime(clean.year, clean.month, clean.day - (clean.weekday - 1));
    return List.generate(
      7,
      (index) => DateTime(monday.year, monday.month, monday.day + index),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final days = _getWeekDays();
    final now = DateTime.now();
    final l10n = AppLocalizations.of(context);
    final weekLetters = l10n.weekDaysLetters;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        border: Border.all(color: AppColors.border(context)),
        boxShadow: isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x06000000),
                  blurRadius: 18,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Row(
        children: days.map((day) {
          final isSelected = _isSameDay(day, selectedDate);
          final isToday = _isSameDay(day, now);
          final dayLetter = weekLetters[(day.weekday - 1) % 7];

          return Expanded(
            child: InkWell(
              onTap: () => onDateSelected(day),
              borderRadius: BorderRadius.circular(16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.fastOutSlowIn,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  border: isSelected
                      ? null
                      : Border.all(
                          color: isToday
                              ? AppColors.primary.withValues(alpha: 0.5)
                              : Colors.transparent,
                        ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dayLetter,
                      maxLines: 1,
                      style: AppTypography.body(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? (isDark ? const Color(0xFF09090B) : const Color(0xFFFAFAFA))
                            : AppColors.textSecondary(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${day.day}',
                      maxLines: 1,
                      style: AppTypography.numeric(
                        fontSize: 15,
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected
                            ? (isDark ? const Color(0xFF09090B) : const Color(0xFFFAFAFA))
                            : AppColors.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.success
                            : (isToday ? AppColors.primary : Colors.transparent),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
