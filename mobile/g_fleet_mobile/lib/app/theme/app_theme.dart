import 'package:flutter/material.dart';

/// Shared automotive palette and Material controls for every customer feature.
abstract final class AppTheme {
  static const navy = Color(0xFF0D1720);
  static const secondaryNavy = Color(0xFF111827);
  static const racingRed = Color(0xFFE51C0D);
  static const redOnDark = Color(0xFFFF786B);
  static const white = Color(0xFFFFFFFF);
  static const background = Color(0xFFF5F6F7);
  static const ink = Color(0xFF111827);
  static const muted = Color(0xFF64748B);
  static const border = Color(0xFFD1D5DB);
  static const pagePadding = 20.0;
  static const sectionSpacing = 24.0;
  static const fieldSpacing = 16.0;
  static const smallSpacing = 8.0;
  static const brandPadding = 12.0;
  static const cardRadius = 16.0;
  static const inputRadius = 14.0;
  static const buttonRadius = 12.0;
  static const dialogRadius = 20.0;
  // Compatibility for callers outside the role-specific theme.
  static const controlRadius = buttonRadius;
  static const controlHeight = 52.0;
  static const formMaxWidth = 440.0;
  static const dashboardMaxWidth = 720.0;

  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final surface = isDark ? secondaryNavy : white;
    final canvas = isDark ? navy : white;
    final foreground = isDark ? white : ink;
    // A slightly deeper slate keeps supporting copy readable on light gray.
    final supporting = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF526174);
    final line = isDark ? const Color(0xFF94A3B8) : muted;
    final subtleLine = isDark ? const Color(0xFF344252) : border;
    final neutral = isDark ? const Color(0xFF202D3B) : background;
    final colors =
        ColorScheme.fromSeed(
          seedColor: racingRed,
          brightness: brightness,
        ).copyWith(
          primary: racingRed,
          onPrimary: white,
          primaryContainer: neutral,
          onPrimaryContainer: foreground,
          secondary: supporting,
          onSecondary: surface,
          secondaryContainer: neutral,
          onSecondaryContainer: foreground,
          tertiary: supporting,
          onTertiary: surface,
          tertiaryContainer: neutral,
          onTertiaryContainer: foreground,
          surface: surface,
          onSurface: foreground,
          onSurfaceVariant: supporting,
          surfaceDim: canvas,
          surfaceBright: surface,
          surfaceContainerLowest: surface,
          surfaceContainerLow: canvas,
          surfaceContainer: neutral,
          surfaceContainerHigh: neutral,
          surfaceContainerHighest: neutral,
          outline: line,
          outlineVariant: subtleLine,
          error: isDark ? const Color(0xFFFFB4AB) : const Color(0xFFB42318),
          onError: isDark ? ink : white,
          errorContainer: isDark
              ? const Color(0xFF491C1C)
              : const Color(0xFFFFEDEA),
          onErrorContainer: isDark
              ? const Color(0xFFFFDAD6)
              : const Color(0xFF7F1D1D),
          inverseSurface: isDark ? white : navy,
          onInverseSurface: isDark ? ink : white,
          inversePrimary: isDark ? racingRed : const Color(0xFFFFB4AB),
          surfaceTint: Colors.transparent,
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(buttonRadius),
    );
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cardRadius),
    );
    final dialogShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(dialogRadius),
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(inputRadius),
      borderSide: BorderSide(color: line),
    );
    final base = ThemeData(useMaterial3: true, colorScheme: colors);
    final text = base.textTheme
        .apply(bodyColor: foreground, displayColor: foreground)
        .copyWith(
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontSize: 23,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
          labelLarge: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        );
    final buttonStyle = FilledButton.styleFrom(
      minimumSize: const Size(48, controlHeight),
      padding: const EdgeInsets.symmetric(
        horizontal: pagePadding,
        vertical: 14,
      ),
      shape: shape,
      textStyle: text.labelLarge,
    );
    return base.copyWith(
      scaffoldBackgroundColor: canvas,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: foreground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        shape: Border(bottom: BorderSide(color: subtleLine)),
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        shadowColor: Colors.black.withValues(alpha: .12),
        margin: EdgeInsets.zero,
        shape: cardShape.copyWith(side: BorderSide(color: subtleLine)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: isDark ? white : racingRed, width: 2),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: colors.error, width: 2),
        ),
        contentPadding: const EdgeInsets.all(fieldSpacing),
        errorMaxLines: 3,
        helperMaxLines: 3,
      ),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: buttonStyle.copyWith(
          backgroundColor: const WidgetStatePropertyAll(racingRed),
          foregroundColor: const WidgetStatePropertyAll(white),
          elevation: const WidgetStatePropertyAll(0),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, controlHeight),
          foregroundColor: foreground,
          side: BorderSide(color: line),
          padding: const EdgeInsets.symmetric(
            horizontal: fieldSpacing,
            vertical: 14,
          ),
          shape: shape,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: isDark ? white : racingRed,
          shape: shape,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: navy,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 80,
        indicatorColor: white,
        indicatorShape: const StadiumBorder(),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? racingRed : white,
            size: 24,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            // Red on navy needs this lighter shade to meet text contrast.
            color: states.contains(WidgetState.selected) ? redOnDark : white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            height: 1.2,
            letterSpacing: -.2,
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: surface,
        selectedColor: neutral,
        surfaceTintColor: Colors.transparent,
        side: BorderSide(color: line),
        shape: const StadiumBorder(),
        labelStyle: text.labelLarge,
        secondaryLabelStyle: text.labelLarge,
        checkmarkColor: isDark ? white : racingRed,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: dialogShape.copyWith(side: BorderSide(color: subtleLine)),
        titleTextStyle: text.titleLarge,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: dialogShape,
        todayForegroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? white
              : (isDark ? redOnDark : racingRed),
        ),
        todayBorder: BorderSide(color: isDark ? redOnDark : racingRed),
        dayForegroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? white
              : states.contains(WidgetState.disabled)
              ? supporting.withValues(alpha: .38)
              : foreground,
        ),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? racingRed : null,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: dialogShape,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: shape,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(shape),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: supporting,
        textColor: foreground,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: fieldSpacing,
          vertical: 4,
        ),
      ),
      dividerTheme: DividerThemeData(color: subtleLine, thickness: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: isDark ? redOnDark : racingRed,
        linearTrackColor: subtleLine,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? white : navy,
        contentTextStyle: TextStyle(color: isDark ? ink : white),
        shape: shape,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
