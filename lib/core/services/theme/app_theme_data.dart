import 'package:material_ui/material_ui.dart';
import 'app_typography.dart';
import 'theme_manager.dart';

class AppTheme {
  static ThemeData get darkTheme => _buildTheme(
        brightness: Brightness.dark,
        scaffoldBg: const Color(0xFF09090B),
        surface: const Color(0xFF121215),
        border: const Color(0xFF27272A),
        textPrimary: const Color(0xFFFAFAFA),
        textSecondary: const Color(0xFFA1A1AA),
        textMuted: const Color(0xFF94949E),
      );

  static ThemeData get lightTheme => _buildTheme(
        brightness: Brightness.light,
        scaffoldBg: const Color(0xFFFAFAFA),
        surface: const Color(0xFFFFFFFF),
        border: const Color(0xFFE4E4E7),
        textPrimary: const Color(0xFF09090B),
        textSecondary: const Color(0xFF52525B),
        textMuted: const Color(0xFF52525B),
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required Color scaffoldBg,
    required Color surface,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required Color textMuted,
  }) {
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final colorScheme = brightness == Brightness.dark
        ? ColorScheme.dark(
            primary: AppColors.primary,
            secondary: AppColors.success,
            secondaryContainer: const Color(0x26EF4444),
            surface: surface,
            error: AppColors.primary,
            onPrimary: Colors.white,
            onSurface: textPrimary,
          )
        : ColorScheme.light(
            primary: AppColors.primary,
            secondary: AppColors.success,
            secondaryContainer: const Color(0x26EF4444),
            surface: surface,
            error: AppColors.primary,
            onPrimary: Colors.white,
            onSurface: textPrimary,
          );

    return ThemeData(
      brightness: brightness,
      fontFamily: AppTypography.family,
      scaffoldBackgroundColor: scaffoldBg,
      colorScheme: colorScheme,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryFill,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: buttonShape,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primaryFill,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: buttonShape,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: AppColors.primaryFill,
        secondarySelectedColor: AppColors.primaryFill,
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? AppColors.primaryFill
                : border,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: AppTypography.body(fontSize: 12, color: textPrimary),
        secondaryLabelStyle: AppTypography.body(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
        showCheckmark: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppColors.cardRadius),
          side: BorderSide(color: border, width: 1),
        ),
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: textPrimary),
      ),
      dividerTheme: DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF18181B),
        contentTextStyle: AppTypography.body(
          color: const Color(0xFFFAFAFA),
          fontSize: 13,
        ),
        actionTextColor: const Color(0xFFFCA5A5),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Color(0xFF27272A), width: 1),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppColors.cardRadius),
          ),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppColors.cardRadius),
          ),
        ),
      ),
      textTheme: AppTypography.buildTextTheme(
        primary: textPrimary,
        secondary: textSecondary,
        muted: textMuted,
      ),
    );
  }
}
