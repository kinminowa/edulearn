import 'package:flutter/material.dart';

/// Palette from the EduLearn Teacher Dashboard design canvas.
abstract final class AppColors {
  static const sidebar = Color(0xFF1F4A35);
  static const sidebarActive = Color(0xFF2E6B45);
  static const sidebarText = Color(0xFFDCE8DF);
  static const sidebarMuted = Color(0xFFC9DCCF);
  static const primary = Color(0xFF2F6B45);
  static const primaryDeep = Color(0xFF1F5A36);
  static const primarySoft = Color(0xFFE8F0E6);

  static const background = Color(0xFFF5F2E8); // warm cream page
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE3E5E0);
  static const divider = Color(0xFFEEF0EC);

  static const ink = Color(0xFF1E2320);
  static const inkSoft = Color(0xFF4A4F4B);
  static const muted = Color(0xFF6B706C);

  static const track = Color(0xFFE8ECE6);
  static const chip = Color(0xFFF1F3EF);
  static const buttonGrey = Color(0xFFF7F8F5);
  static const buttonBorder = Color(0xFFD5D9D2);

  static const gold = Color(0xFFE9B949); // logo
  static const amber = Color(0xFF8A5A00); // 5.3:1 on amberSoft
  static const amberSoft = Color(0xFFFBF1D9);
  static const blue = Color(0xFF2F63C9);
  static const blueSoft = Color(0xFFE6EEFD);
  // Darker than the canvas red so text keeps 4.5:1 on redSoft (WCAG AA).
  static const red = Color(0xFFB3342E);
  static const redSoft = Color(0xFFFBE3E2);
  static const link = Color(0xFF2F63C9);
  static const purple = Color(0xFF7B4FD8); // attendance (reports)
  static const purpleSoft = Color(0xFFEFE8FD);
  static const chartGreen = Color(0xFF2F6B45);

  /// Series colors for classes (chart lines, legend dots, thumbnails).
  static const classPalette = <Color>[
    Color(0xFF2F6B45), // Grade 4 – Rizal (green)
    Color(0xFFE9B949), // Grade 5 – Bonifacio (gold)
    Color(0xFF4C84F0), // Grade 6 – Mabini (blue)
    Color(0xFF7B4FD8),
    Color(0xFFE0524C),
  ];

  static Color forClass(int index) =>
      classPalette[index.abs() % classPalette.length];
}

/// Foreground/background pairs used by icon badges, pills and avatars.
enum Tone {
  green(AppColors.primary, AppColors.primarySoft),
  blue(AppColors.blue, AppColors.blueSoft),
  amber(AppColors.amber, AppColors.amberSoft),
  red(AppColors.red, AppColors.redSoft),
  purple(AppColors.purple, AppColors.purpleSoft),
  neutral(AppColors.muted, AppColors.chip);

  const Tone(this.fg, this.bg);
  final Color fg;
  final Color bg;
}

abstract final class AppText {
  static const greeting =
      TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.25);
  static const sectionTitle =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.ink);
  static const itemTitle =
      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink);
  static const body =
      TextStyle(fontSize: 13, fontWeight: FontWeight.w400, color: AppColors.ink);
  static const meta =
      TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.muted);
  static const label =
      TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.inkSoft);
  static const statValue =
      TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.15);
  static const dialogTitle =
      TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink);
}

abstract final class AppDecorations {
  static final card = BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(12),
    border: Border.all(color: AppColors.border),
    boxShadow: const [
      BoxShadow(color: Color(0x0D1E2320), blurRadius: 3, offset: Offset(0, 1)),
    ],
  );
}

/// Layout breakpoints for the responsive shell.
abstract final class Breakpoints {
  /// Below this: drawer navigation + single column.
  static const compact = 700.0;

  /// At or above this: full sidebar with labels.
  static const wide = 1100.0;
}

abstract final class AppTheme {
  /// Poppins, bundled with this package in every weight the design uses.
  static const fontFamily = 'Poppins';
  static const fontPackage = 'edulearn_ui';

  static TextStyle font({double? size, FontWeight? weight, Color? color}) => TextStyle(
        fontFamily: fontFamily,
        package: fontPackage,
        fontSize: size,
        fontWeight: weight,
        color: color,
      );

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      package: fontPackage,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        surface: AppColors.surface,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );

    final radius = BorderRadius.circular(8);
    OutlineInputBorder outline(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: c, width: w),
        );

    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
      dividerColor: AppColors.divider,
      dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 13),
        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 13),
        border: outline(AppColors.buttonBorder),
        enabledBorder: outline(AppColors.buttonBorder),
        focusedBorder: outline(AppColors.primary, 1.6),
        errorBorder: outline(AppColors.red),
        focusedErrorBorder: outline(AppColors.red, 1.6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: font(size: 13, weight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          backgroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          side: const BorderSide(color: AppColors.buttonBorder),
          shape: RoundedRectangleBorder(borderRadius: radius),
          textStyle: font(size: 13, weight: FontWeight.w500),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.link,
          textStyle: font(size: 13, weight: FontWeight.w500),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x291E2320),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
        textStyle: font(size: 13, color: AppColors.ink),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: font(size: 13, color: Colors.white, weight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(6)),
        textStyle: font(size: 12, color: Colors.white),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
    );
  }
}
