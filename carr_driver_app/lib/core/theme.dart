import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CarrColors {
  // Brand
  static const primary = Color(0xFFFFC928);
  static const primaryHover = Color(0xFFE5AD00);
  static const accent = Color(0xFFFFC928);

  static const brandLight = Color(0xFF171717);
  static const brandDark = Color(0xFFFFC928);

  // Light theme
  static const pageLight = Color(0xFFF5F5F5);
  static const cardLight = Color(0xFFFFFFFF);
  static const inkLight = Color(0xFF171717);
  static const mutedLight = Color(0xFF707070);
  static const lineLight = Color(0xFFE5E5E5);

  // Dark theme
  static const pageDark = Color(0xFF101010);
  static const cardDark = Color(0xFF1C1C1C);
  static const inkDark = Color(0xFFFFFFFF);
  static const mutedDark = Color(0xFFB3B3B3);
  static const lineDark = Color(0xFF333333);

  // Driver app surfaces
  static const sidebarDark = Color(0xFF080808);

  // Status colors
  static const danger = Color(0xFFE5484D);
  static const success = Color(0xFF16A36A);
  static const warning = Color(0xFFF59E0B);
  static const info = Color(0xFF3B82F6);

  // Driver-specific status colors
  static const online = Color(0xFF16A36A);
  static const offline = Color(0xFF808080);
  static const activeRide = Color(0xFFFFC928);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color brand(BuildContext context) =>
      isDark(context) ? brandDark : brandLight;

  static Color card(BuildContext context) =>
      isDark(context) ? cardDark : cardLight;

  static Color ink(BuildContext context) =>
      isDark(context) ? inkDark : inkLight;

  static Color muted(BuildContext context) =>
      isDark(context) ? mutedDark : mutedLight;

  static Color line(BuildContext context) =>
      isDark(context) ? lineDark : lineLight;
}

class CarrTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: CarrColors.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: CarrColors.primary,
      onPrimary: CarrColors.brandLight,
      secondary: CarrColors.brandLight,
      onSecondary: Colors.white,
      surface: CarrColors.cardLight,
      onSurface: CarrColors.inkLight,
      error: CarrColors.danger,
    );

    return _build(
      scheme: scheme,
      dark: false,
      page: CarrColors.pageLight,
      card: CarrColors.cardLight,
      ink: CarrColors.inkLight,
      muted: CarrColors.mutedLight,
      line: CarrColors.lineLight,
    );
  }

  static ThemeData get dark {
    final scheme = ColorScheme.fromSeed(
      seedColor: CarrColors.primary,
      brightness: Brightness.dark,
    ).copyWith(
      primary: CarrColors.primary,
      onPrimary: CarrColors.brandLight,
      secondary: CarrColors.primary,
      onSecondary: CarrColors.brandLight,
      surface: CarrColors.cardDark,
      onSurface: CarrColors.inkDark,
      error: const Color(0xFFF87171),
    );

    return _build(
      scheme: scheme,
      dark: true,
      page: CarrColors.pageDark,
      card: CarrColors.cardDark,
      ink: CarrColors.inkDark,
      muted: CarrColors.mutedDark,
      line: CarrColors.lineDark,
    );
  }

  static ThemeData _build({
    required ColorScheme scheme,
    required bool dark,
    required Color page,
    required Color card,
    required Color ink,
    required Color muted,
    required Color line,
  }) {
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Plus Jakarta Sans',
    );

    return base.copyWith(
      scaffoldBackgroundColor: page,

      textTheme: base.textTheme.apply(
        bodyColor: ink,
        displayColor: ink,
      ),

      appBarTheme: AppBarTheme(
        backgroundColor: dark ? CarrColors.sidebarDark : Colors.white,
        foregroundColor: ink,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),

      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: line),
        ),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        hintStyle: TextStyle(color: muted, fontSize: 14),
        labelStyle: TextStyle(color: muted),
        prefixIconColor: muted,
        suffixIconColor: muted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: CarrColors.primaryHover,
            width: 1.8,
          ),
        ),
      ),

      // Yellow buttons with black text
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: CarrColors.primary,
          foregroundColor: CarrColors.brandLight,
          disabledBackgroundColor: muted.withValues(alpha: 0.2),
          disabledForegroundColor: muted,
          padding: const EdgeInsets.symmetric(
            horizontal: 22,
            vertical: 16,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
          textStyle: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: BorderSide(color: line),
          padding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: dark ? CarrColors.primary : CarrColors.brandLight,
        ),
      ),

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: card,
        selectedItemColor: dark ? CarrColors.primary : CarrColors.brandLight,
        unselectedItemColor: muted,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: CarrColors.primary.withValues(alpha: 0.2),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w500,
            color: ink,
          ),
        ),
      ),

      dividerTheme: DividerThemeData(
        color: line,
        thickness: 1,
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? CarrColors.brandLight
              : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? CarrColors.primary : line,
        ),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? CarrColors.primary
              : Colors.transparent,
        ),
        checkColor: WidgetStateProperty.all(
          CarrColors.brandLight,
        ),
        side: BorderSide(color: muted),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? CarrColors.cardDark : CarrColors.brandLight,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'Plus Jakarta Sans',
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: CarrColors.primary,
        linearTrackColor: line,
      ),

      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: CarrColors.primary,
        foregroundColor: CarrColors.brandLight,
        elevation: 2,
      ),
    );
  }
}

class ThemeController {
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.system);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();

    switch (prefs.getString('carr-theme')) {
      case 'light':
        mode.value = ThemeMode.light;
        break;
      case 'dark':
        mode.value = ThemeMode.dark;
        break;
      default:
        mode.value = ThemeMode.system;
    }
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      'carr-theme',
      value == ThemeMode.light
          ? 'light'
          : value == ThemeMode.dark
              ? 'dark'
              : 'system',
    );
  }

  static Future<void> toggle(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await set(
      isDark ? ThemeMode.light : ThemeMode.dark,
    );
  }
}
