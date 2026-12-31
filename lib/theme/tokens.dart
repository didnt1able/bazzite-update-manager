import 'package:material_ui/material_ui.dart';

/// Design tokens for Bazzite Update Manager.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double page = 28;
  static const double maxContent = 1100;
}

class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double pill = 999;
}

class BazziteColors {
  static const Color bg = Color(0xFF0B0A0F);
  static const Color surface = Color(0xFF13111A);
  static const Color surfaceElevated = Color(0xFF1A1724);
  static const Color surfaceHover = Color(0xFF221E2E);
  static const Color surfaceHighlight = Color(0xFF2A2538);
  static const Color border = Color(0xFF2A2538);
  static const Color borderSubtle = Color(0xFF1F1B2A);

  static const Color purple = Color(0xFF7C3AED);
  static const Color purpleLight = Color(0xFFA78BFA);
  static const Color purpleSoft = Color(0x227C3AED);
  static const Color purpleGlow = Color(0x147C3AED);

  static const Color green = Color(0xFF34D399);
  static const Color greenSoft = Color(0x1A34D399);
  static const Color amber = Color(0xFFFBBF24);
  static const Color amberSoft = Color(0x1AFBBF24);
  static const Color cyan = Color(0xFF38BDF8);
  static const Color cyanSoft = Color(0x1A38BDF8);
  static const Color red = Color(0xFFF87171);
  static const Color redStrong = Color(0xFFDC2626);
  static const Color redSoft = Color(0x1AF87171);

  static const Color textPrimary = Color(0xFFF5F3FF);
  static const Color textSecondary = Color(0xFFA8A0BC);
  static const Color textMuted = Color(0xFF948CB0);
}

class AppType {
  static const String fontSans = 'Inter';
  static const String fontMono = 'JetBrainsMono';

  static TextStyle display({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        height: 1.15,
        color: color ?? BazziteColors.textPrimary,
      );

  static TextStyle title({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.35,
        height: 1.25,
        color: color ?? BazziteColors.textPrimary,
      );

  static TextStyle headline({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.3,
        color: color ?? BazziteColors.textPrimary,
      );

  static TextStyle body({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: color ?? BazziteColors.textSecondary,
      );

  static TextStyle bodyStrong({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: color ?? BazziteColors.textPrimary,
      );

  static TextStyle label({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
        height: 1.3,
        color: color ?? BazziteColors.textSecondary,
      );

  static TextStyle caption({Color? color}) => TextStyle(
        fontFamily: fontSans,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        height: 1.35,
        color: color ?? BazziteColors.textMuted,
      );

  static TextStyle mono({Color? color, double size = 12.5}) => TextStyle(
        fontFamily: fontMono,
        fontSize: size,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: color ?? BazziteColors.textPrimary,
      );
}
