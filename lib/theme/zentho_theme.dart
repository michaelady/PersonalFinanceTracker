import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'zentho_colors.dart';

abstract final class ZenthoTheme {
  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.light(
        primary: ZenthoColors.tealDeep,
        onPrimary: Colors.white,
        secondary: ZenthoColors.amber,
        onSecondary: ZenthoColors.ink,
        surface: Colors.white,
        onSurface: ZenthoColors.ink,
        error: ZenthoColors.coral,
        outline: ZenthoColors.line,
      ),
      scaffoldBackgroundColor: ZenthoColors.creamMist,
    );

    // google_fonts still returns the deprecated framework TextTheme, which is
    // a different type from material_ui's TextTheme. Apply each face to the
    // material_ui styles instead.
    final display = _withFace(
      base.textTheme,
      (style) => GoogleFonts.fraunces(textStyle: style),
    );
    final body = _withFace(
      base.textTheme,
      (style) => GoogleFonts.dmSans(textStyle: style),
    );

    return base.copyWith(
      textTheme: body.copyWith(
        displayLarge: display.displayLarge?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
          letterSpacing: -1.2,
        ),
        displayMedium: display.displayMedium?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.8,
        ),
        displaySmall: display.displaySmall?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
        ),
        headlineLarge: display.headlineLarge?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
        ),
        headlineMedium: display.headlineMedium?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
        ),
        headlineSmall: display.headlineSmall?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
        ),
        titleLarge: body.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: ZenthoColors.ink,
        ),
        titleMedium: body.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: ZenthoColors.ink,
        ),
        bodyLarge: body.bodyLarge?.copyWith(color: ZenthoColors.ink),
        bodyMedium: body.bodyMedium?.copyWith(color: ZenthoColors.inkMuted),
        labelLarge: body.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: ZenthoColors.ink,
        titleTextStyle: display.titleLarge?.copyWith(
          color: ZenthoColors.ink,
          fontWeight: FontWeight.w600,
          fontSize: 22,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ZenthoColors.tealDeep,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.85),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: ZenthoColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: ZenthoColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: ZenthoColors.teal, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: ZenthoColors.coral),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: ZenthoColors.coral, width: 1.6),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.92),
        indicatorColor: ZenthoColors.mint,
        labelTextStyle: WidgetStatePropertyAll(
          body.labelMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: ZenthoColors.line,
        thickness: 1,
      ),
    );
  }

  static TextTheme _withFace(
    TextTheme theme,
    TextStyle Function(TextStyle? style) face,
  ) {
    TextStyle? map(TextStyle? style) => style == null ? null : face(style);
    return TextTheme(
      displayLarge: map(theme.displayLarge),
      displayMedium: map(theme.displayMedium),
      displaySmall: map(theme.displaySmall),
      headlineLarge: map(theme.headlineLarge),
      headlineMedium: map(theme.headlineMedium),
      headlineSmall: map(theme.headlineSmall),
      titleLarge: map(theme.titleLarge),
      titleMedium: map(theme.titleMedium),
      titleSmall: map(theme.titleSmall),
      bodyLarge: map(theme.bodyLarge),
      bodyMedium: map(theme.bodyMedium),
      bodySmall: map(theme.bodySmall),
      labelLarge: map(theme.labelLarge),
      labelMedium: map(theme.labelMedium),
      labelSmall: map(theme.labelSmall),
    );
  }
}
