import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

export 'tokens.dart';

ThemeData buildBazziteTheme() {
  const colorScheme = ColorScheme.dark(
    primary: BazziteColors.purpleLight,
    onPrimary: Color(0xFF160B2E),
    primaryContainer: Color(0xFF3B1A6E),
    onPrimaryContainer: Color(0xFFEBD9FF),
    secondary: BazziteColors.cyan,
    onSecondary: Color(0xFF071B24),
    tertiary: BazziteColors.amber,
    surface: BazziteColors.surface,
    onSurface: BazziteColors.textPrimary,
    surfaceContainerLowest: BazziteColors.bg,
    surfaceContainerLow: BazziteColors.surface,
    surfaceContainer: BazziteColors.surfaceElevated,
    surfaceContainerHigh: BazziteColors.surfaceHover,
    outline: BazziteColors.border,
    outlineVariant: BazziteColors.borderSubtle,
    error: BazziteColors.red,
    onError: Color(0xFF2B0B0B),
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: BazziteColors.bg,
    fontFamily: AppType.fontSans,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: AppType.fontSans,
      bodyColor: BazziteColors.textPrimary,
      displayColor: BazziteColors.textPrimary,
    ),
    cardTheme: CardThemeData(
      color: BazziteColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: const BorderSide(color: BazziteColors.border, width: 1),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: BazziteColors.borderSubtle,
      thickness: 1,
      space: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: BazziteColors.surfaceElevated,
      hintStyle: AppType.body(color: BazziteColors.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: BazziteColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: BazziteColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide:
            const BorderSide(color: BazziteColors.purpleLight, width: 1.4),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: BazziteColors.surfaceElevated,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: BazziteColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: BazziteColors.border),
        ),
      ),
      menuStyle: MenuStyle(
        backgroundColor:
            const WidgetStatePropertyAll(BazziteColors.surfaceElevated),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: const BorderSide(color: BazziteColors.border),
          ),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BazziteColors.purple,
        foregroundColor: Colors.white,
        disabledBackgroundColor: BazziteColors.surfaceHighlight,
        disabledForegroundColor: BazziteColors.textMuted.withValues(alpha: 0.65),
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: AppType.bodyStrong(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BazziteColors.textPrimary,
        disabledForegroundColor: BazziteColors.textMuted.withValues(alpha: 0.55),
        side: const BorderSide(color: BazziteColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textStyle: AppType.bodyStrong(),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: BazziteColors.purpleLight,
        textStyle: AppType.bodyStrong(color: BazziteColors.purpleLight),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: BazziteColors.textSecondary,
        disabledForegroundColor: BazziteColors.textMuted.withValues(alpha: 0.35),
        hoverColor: BazziteColors.surfaceHover,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      checkmarkColor: BazziteColors.purpleLight,
      backgroundColor: BazziteColors.surfaceElevated,
      selectedColor: BazziteColors.purpleSoft,
      side: const BorderSide(color: BazziteColors.border),
      labelStyle: AppType.label(color: BazziteColors.textPrimary),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: BazziteColors.surfaceElevated,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: const BorderSide(color: BazziteColors.border),
      ),
      titleTextStyle: AppType.headline(),
      contentTextStyle: AppType.body(),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: BazziteColors.surfaceElevated,
      contentTextStyle: AppType.body(color: BazziteColors.textPrimary),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: BazziteColors.border),
      ),
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return BazziteColors.textMuted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return BazziteColors.purple;
        }
        return BazziteColors.surfaceHighlight;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: BazziteColors.purpleLight,
      circularTrackColor: BazziteColors.border,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: BazziteColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: BazziteColors.border),
      ),
      textStyle: AppType.caption(color: BazziteColors.textPrimary),
      waitDuration: const Duration(milliseconds: 400),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(8),
      radius: const Radius.circular(8),
      thumbColor: WidgetStatePropertyAll(
        BazziteColors.textMuted.withValues(alpha: 0.45),
      ),
    ),
  );
}
