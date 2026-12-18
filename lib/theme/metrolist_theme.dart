import 'package:flutter/material.dart';

class MetrolistTheme {
  static const Color defaultSeed = Color(0xFF425F89);

  static final _defaultLight = ColorScheme.fromSeed(seedColor: defaultSeed);

  static ThemeData build(ColorScheme scheme, [String? fontFamily]) {
    final isDark = scheme.brightness == Brightness.dark;
    // Match desktop v14's default light palette without overriding artwork themes.
    if (!isDark && scheme == _defaultLight) {
      scheme = scheme.copyWith(
        primary: const Color(0xff426189),
        primaryContainer: const Color(0xffafcefd),
        onSurface: const Color(0xff2e333a),
        onSurfaceVariant: const Color(0xff5b5f67),
        outlineVariant: const Color(0xffaeb2bb),
        surface: const Color(0xfff9f9fe),
        surfaceContainer: const Color(0xffeceef5),
        surfaceContainerHigh: const Color(0xffe8eaf2),
        onSecondaryContainer: const Color(0xff475263),
      );
    }
    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surfaceContainer,
      cardColor: scheme.surfaceContainer,
      dividerColor: scheme.outlineVariant.withValues(alpha: 0.35),
      splashFactory: InkSparkle.splashFactory,
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        selectedIconTheme: IconThemeData(
          color: scheme.onSecondaryContainer,
          size: 24,
        ),
        unselectedIconTheme: IconThemeData(
          color: scheme.onSurfaceVariant,
          size: 24,
        ),
        selectedLabelTextStyle: TextStyle(
          fontSize: 13,
          height: 20 / 13,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 13,
          height: 20 / 13,
          fontWeight: FontWeight.w500,
          color: scheme.onSurfaceVariant,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        side: BorderSide.none,
        backgroundColor: scheme.surfaceContainer,
        selectedColor: scheme.primaryContainer,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark
              ? scheme.surfaceContainerHighest
              : scheme.inverseSurface,
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }
}
