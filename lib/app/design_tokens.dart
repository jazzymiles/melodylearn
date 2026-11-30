import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xffeeeee8);
  static const surface = Color(0xfffaf9f5);
  static const primary = Color(0xff326b52);
  static const text = Color(0xff25352d);
  static const textMuted = Color(0xff6d786f);
  static const border = Color(0xffdedfd7);
  static const controlFill = Color(0xfff5f4ee);
  static const target = Color(0xffac761e);
  static const leftHand = Color(0xff2f6f6a);
  static const pressed = Color(0xff7cae8b);
  static const wrong = Color(0xffb84a3c);
}

/// Colors shared by Flutter controls, the piano and painted music notation.
@immutable
class AppPalette {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.controlFill,
    required this.text,
    required this.textMuted,
    required this.border,
    required this.primary,
    required this.primaryForeground,
    required this.primaryTint,
    required this.target,
    required this.targetFill,
    required this.targetBlackKey,
    required this.targetTint,
    required this.targetForeground,
    required this.leftHand,
    required this.leftHandFill,
    required this.leftHandBlackKey,
    required this.leftHandTint,
    required this.leftHandForeground,
    required this.pressed,
    required this.wrong,
    required this.wrongFill,
    required this.wrongBlackKey,
    required this.wrongTint,
    required this.wrongForeground,
    required this.warn,
    required this.clean,
    required this.whiteKey,
    required this.blackKey,
  });

  final Color background;
  final Color surface;
  final Color controlFill;
  final Color text;
  final Color textMuted;
  final Color border;
  final Color primary;
  final Color primaryForeground;
  final Color primaryTint;
  final Color target;
  final Color targetFill;
  final Color targetBlackKey;
  final Color targetTint;
  final Color targetForeground;
  final Color leftHand;
  final Color leftHandFill;
  final Color leftHandBlackKey;
  final Color leftHandTint;
  final Color leftHandForeground;
  final Color pressed;
  final Color wrong;
  final Color wrongFill;
  final Color wrongBlackKey;
  final Color wrongTint;
  final Color wrongForeground;
  final Color warn;
  final Color clean;
  final Color whiteKey;
  final Color blackKey;

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  static const light = AppPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    controlFill: AppColors.controlFill,
    text: AppColors.text,
    textMuted: AppColors.textMuted,
    border: AppColors.border,
    primary: AppColors.primary,
    primaryForeground: Color(0xfffffef9),
    primaryTint: Color(0xffe3ebe1),
    target: AppColors.target,
    targetFill: Color(0xfff1d9a4),
    targetBlackKey: Color(0xffd89b3c),
    targetTint: Color(0xfff3e2be),
    targetForeground: Color(0xff664921),
    leftHand: AppColors.leftHand,
    leftHandFill: Color(0xffcbe3e0),
    leftHandBlackKey: Color(0xff3b7a75),
    leftHandTint: Color(0xffdcebe8),
    leftHandForeground: Color(0xff1f4f4b),
    pressed: AppColors.pressed,
    wrong: AppColors.wrong,
    wrongFill: Color(0xffe69a8f),
    wrongBlackKey: Color(0xffc45b4d),
    wrongTint: Color(0xfff6dfdc),
    wrongForeground: Color(0xff7a271d),
    warn: Color(0xffe2b25e),
    clean: Color(0xff8ab699),
    whiteKey: Color(0xfffffefa),
    blackKey: Color(0xff313b35),
  );

  static const dark = AppPalette(
    background: Color(0xff121614),
    surface: Color(0xff1b201d),
    controlFill: Color(0xff232a25),
    text: Color(0xffe7eee7),
    textMuted: Color(0xffa5b0a7),
    border: Color(0xff364039),
    primary: Color(0xffa7ceb5),
    primaryForeground: Color(0xff163525),
    primaryTint: Color(0xff2c4031),
    target: Color(0xffedbb66),
    targetFill: Color(0xff755622),
    targetBlackKey: Color(0xffb8822d),
    targetTint: Color(0xff3d3019),
    targetForeground: Color(0xfff8dfac),
    leftHand: Color(0xff7cc4be),
    leftHandFill: Color(0xff29534f),
    leftHandBlackKey: Color(0xff4a8e88),
    leftHandTint: Color(0xff1d3634),
    leftHandForeground: Color(0xffd9f2ef),
    pressed: Color(0xff93c4a2),
    wrong: Color(0xffe4897c),
    wrongFill: Color(0xff8c3d33),
    wrongBlackKey: Color(0xffa94a3e),
    wrongTint: Color(0xff3b201d),
    wrongForeground: Color(0xfffadad6),
    warn: Color(0xffc99a45),
    clean: Color(0xff5d9471),
    whiteKey: Color(0xffeceee8),
    blackKey: Color(0xff343e37),
  );
}

abstract final class AppSpacing {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

abstract final class AppRadii {
  static const inner = 6.0;
  static const control = 8.0;
  static const surface = 12.0;
}

abstract final class AppShadows {
  static const primarySurface = [
    BoxShadow(color: Color(0x10263e30), blurRadius: 24, offset: Offset(0, 8)),
  ];
}
