import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart';
import 'package:ui_kit/ui_kit.dart' show AppDialogTheme;
import 'app_colors.dart';
import 'app_typography.dart';
import 'app_spacing.dart';
import 'app_radius.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,

      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.backgroundLight,

      fontFamily: AppTypography.fontFamily,

      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        secondary: AppColors.primaryVariant,
        surface: AppColors.surfaceLight,
        error: AppColors.error,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.textPrimaryLight,
        onSurfaceVariant: AppColors.textSecondaryLight,
        outline: AppColors.borderLight,
        outlineVariant: AppColors.borderLight,
        onError: Colors.white,
      ),

      dividerColor: AppColors.borderLight,

      extensions: [
        AppDialogTheme(
          backgroundColor: Colors.white,
          borderColor: AppColors.borderLight,
          subtleSurfaceColor: AppColors.surfaceLight,
          sectionCardColor: AppColors.surfaceLight,
          accentColor: AppColors.primary,
          onAccentColor: Colors.black,
          badgeBackgroundColor: AppColors.primary.withValues(alpha: 0.14),
          badgeForegroundColor: const Color(0xFFB45309),
          dialogRadius: 22,
          cardRadius: AppRadius.md,
          buttonRadius: AppRadius.md,
          buttonMinHeight: 50,
          showHeaderDivider: false,
        ),
      ],

      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surfaceLight,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.textPrimaryLight),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimaryLight,
        ),
      ),

      textTheme: _buildTextTheme(
        AppColors.textPrimaryLight,
        AppColors.textSecondaryLight,
      ),

      iconTheme: const IconThemeData(color: AppColors.textPrimaryLight),

      elevatedButtonTheme: _buildElevatedButtonTheme(),

      inputDecorationTheme: _buildInputDecorationTheme(
        fillColor: AppColors.surfaceLight,
        borderColor: AppColors.borderLight,
        textColor: AppColors.textPrimaryLight,
      ),

      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.surfaceLight,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
      ),

      dialogTheme: _buildDialogTheme(
        backgroundColor: Colors.white,
        borderColor: AppColors.borderLight,
        titleColor: AppColors.textPrimaryLight,
        contentColor: AppColors.textPrimaryLight,
      ),

      dividerTheme: const DividerThemeData(thickness: 1, space: 1),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surfaceLight,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondaryLight,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),

      cupertinoOverrideTheme: const CupertinoThemeData(
        primaryColor: AppColors.primary,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,

      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.backgroundDark,

      fontFamily: AppTypography.fontFamily,

      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        secondary: AppColors.primaryVariant,
        surface: AppColors.surfaceDark,
        error: AppColors.error,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.textPrimaryDark,
        onSurfaceVariant: AppColors.textSecondaryDark,
        outline: AppColors.borderDark,
        outlineVariant: AppColors.borderDark,
        onError: Colors.white,
      ),

      dividerColor: AppColors.borderDark,

      extensions: [
        AppDialogTheme(
          backgroundColor: AppColors.surfaceDark,
          borderColor: AppColors.borderDark,
          subtleSurfaceColor: AppColors.backgroundDark,
          sectionCardColor: AppColors.fieldDark,
          accentColor: AppColors.primary,
          onAccentColor: Colors.black,
          badgeBackgroundColor: AppColors.primary.withValues(alpha: 0.2),
          badgeForegroundColor: AppColors.primary,
          dialogRadius: 22,
          cardRadius: AppRadius.md,
          buttonRadius: AppRadius.md,
          buttonMinHeight: 50,
          showHeaderDivider: false,
        ),
      ],

      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.backgroundDark,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: true,
        iconTheme: IconThemeData(color: AppColors.textPrimaryDark),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: AppColors.textPrimaryDark,
        ),
      ),

      textTheme: _buildTextTheme(
        AppColors.textPrimaryDark,
        AppColors.textSecondaryDark,
      ),

      iconTheme: const IconThemeData(color: AppColors.textPrimaryDark),

      elevatedButtonTheme: _buildElevatedButtonTheme(),

      inputDecorationTheme: _buildInputDecorationTheme(
        fillColor: AppColors.fieldDark,
        borderColor: AppColors.borderDark,
        textColor: AppColors.textPrimaryDark,
      ),

      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
      ),

      dialogTheme: _buildDialogTheme(
        backgroundColor: AppColors.surfaceDark,
        borderColor: AppColors.borderDark,
        titleColor: AppColors.textPrimaryDark,
        contentColor: AppColors.textPrimaryDark,
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surfaceDark,
        surfaceTintColor: Colors.transparent,
      ),

      dividerTheme: const DividerThemeData(thickness: 1, space: 1),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.bottomNavDark,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondaryDark,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),

      cupertinoOverrideTheme: const CupertinoThemeData(
        primaryColor: AppColors.primary,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }

  static TextTheme _buildTextTheme(Color primaryColor, Color secondaryColor) {
    return TextTheme(
      headlineLarge: AppTypography.headlineLarge.copyWith(color: primaryColor),
      headlineMedium: AppTypography.headlineMedium.copyWith(
        color: primaryColor,
      ),
      titleLarge: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: primaryColor,
      ),
      titleMedium: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: primaryColor,
      ),
      titleSmall: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: primaryColor,
      ),
      bodyLarge: AppTypography.bodyMedium.copyWith(
        fontSize: 15,
        color: primaryColor,
      ),
      bodyMedium: AppTypography.bodyMedium.copyWith(color: secondaryColor),
      bodySmall: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 12.5,
        color: secondaryColor,
      ),
      labelLarge: AppTypography.labelLarge.copyWith(color: primaryColor),
      labelMedium: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: primaryColor,
      ),
      labelSmall: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: secondaryColor,
      ),
    );
  }

  static ElevatedButtonThemeData _buildElevatedButtonTheme() {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(double.infinity, 54),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.mdRadius),
        textStyle: AppTypography.labelLarge,
      ),
    );
  }

  static InputDecorationTheme _buildInputDecorationTheme({
    required Color fillColor,
    required Color borderColor,
    required Color textColor,
  }) {
    return InputDecorationTheme(
      filled: true,
      fillColor: fillColor,

      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),

      hintStyle: AppTypography.bodyMedium.copyWith(color: AppColors.textHint),

      labelStyle: TextStyle(color: textColor),

      border: OutlineInputBorder(
        borderRadius: AppRadius.mdRadius,
        borderSide: BorderSide(color: borderColor),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdRadius,
        borderSide: BorderSide(color: borderColor),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdRadius,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),

      errorBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdRadius,
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }

  static DialogThemeData _buildDialogTheme({
    required Color backgroundColor,
    required Color borderColor,
    required Color titleColor,
    required Color contentColor,
  }) {
    return DialogThemeData(
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor),
      ),
      titleTextStyle: AppTypography.headlineMedium.copyWith(
        fontSize: 16.5,
        fontWeight: FontWeight.bold,
        color: titleColor,
      ),
      contentTextStyle: AppTypography.bodyMedium.copyWith(
        fontSize: 14,
        color: contentColor,
        height: 1.5,
      ),
    );
  }
}
