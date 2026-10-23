import 'package:flutter/material.dart';

const forest = Color(0xFF087C35);
const ink = Color(0xFF193C29);
const mint = Color(0xFFEAF5E6);
const gold = Color(0xFFE4BF64);
ThemeData eduTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: forest,
    primary: forest,
    surface: const Color(0xFFFAFCF8),
  ),
  scaffoldBackgroundColor: const Color(0xFFFAFCF8),
  textTheme: const TextTheme(
    headlineLarge: TextStyle(
      fontSize: 38,
      fontWeight: FontWeight.w900,
      color: ink,
      letterSpacing: -1.4,
    ),
    headlineMedium: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: ink,
    ),
    titleLarge: TextStyle(
      fontSize: 21,
      fontWeight: FontWeight.w800,
      color: ink,
    ),
    bodyMedium: TextStyle(fontSize: 14, color: ink, height: 1.5),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(double.infinity, 54),
      backgroundColor: forest,
      textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFFD7E4D4)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Color(0xFFD7E4D4)),
    ),
  ),
);

/// Figma login typography, scoped so game screens keep their current layout.
ThemeData loginTypographyTheme(ThemeData base) => base.copyWith(
  textTheme: base.textTheme.apply(fontFamily: 'Montserrat'),
  primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Montserrat'),
  filledButtonTheme: FilledButtonThemeData(
    style: base.filledButtonTheme.style?.copyWith(
      textStyle: const WidgetStatePropertyAll(
        TextStyle(
          fontFamily: 'Montserrat',
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      textStyle: const TextStyle(fontFamily: 'Montserrat'),
    ),
  ),
  inputDecorationTheme: base.inputDecorationTheme.copyWith(
    labelStyle: const TextStyle(
      fontFamily: 'Montserrat',
      fontWeight: FontWeight.w600,
    ),
  ),
);

class Brand extends StatelessWidget {
  const Brand({super.key, this.large = false});
  final bool large;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Icon(Icons.auto_stories_rounded, size: large ? 48 : 28, color: forest),
      Text(
        'EduLearn',
        style: TextStyle(
          fontFamily: 'Baloo',
          fontSize: large ? 36 : 22,
          fontWeight: FontWeight.w400,
          color: forest,
          letterSpacing: 0,
        ),
      ),
    ],
  );
}
