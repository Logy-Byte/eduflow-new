import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppConstants {
  static const String appName = 'EduFlow';
  static const String tagline = 'Next-Gen School & University Management OS';

  // Base API configuration (port 8020 for EduFlow)
  static const String baseDomain = 'eduflow.logybyte.in';
  static const String productionApiUrl = 'https://api.eduflow.logybyte.in/api';

  static String get apiBaseUrl {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
    if (kReleaseMode) {
      return productionApiUrl;
    }
    if (kIsWeb) {
      return '/api';
    }
    // Android emulator uses 10.0.2.2, iOS / Desktop uses localhost
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8020/api'
        : 'http://localhost:8020/api';
  }

  // Educational Brand Palette (EduFlow Indigo & Emerald)
  static const Color primaryIndigo = Color(0xFF4F46E5);
  static const Color primaryDark = Color(0xFF3730A3);
  static const Color primaryLight = Color(0xFFEEF2FF);
  static const Color accentEmerald = Color(0xFF059669);
  static const Color accentAmber = Color(0xFFD97706);
  static const Color accentRose = Color(0xFFE11D48);

  // Surfaces & Backgrounds
  static const Color lightBackground = Color(0xFFF8FAFC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E8F0);

  static const Color darkBackground = Color(0xFF0F172A);
  static const Color darkSurface = Color(0xFF1E293B);
  static const Color darkBorder = Color(0xFF334155);
  static const Color darkSlate = Color(0xFF1E293B);

  /// Accent colors a user can choose in Settings. The first is the default brand color.
  static const List<Color> accentChoices = [
    primaryIndigo,
    Color(0xFF0D9488),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFFDB2777),
    Color(0xFFEA580C),
  ];

  /// A darker shade of [c] for gradients and pressed states.
  static Color darken(Color c, [double amount = 0.12]) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withLightness((hsl.lightness - amount).clamp(0.0, 1.0)).toColor();
  }

  static ThemeData get lightTheme => themeFor(primaryIndigo, Brightness.light);
  static ThemeData get darkTheme => themeFor(primaryIndigo, Brightness.dark);

  /// Builds the app theme from an accent color.
  static ThemeData themeFor(Color accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final surface = dark ? darkSurface : lightSurface;
    final border = dark ? darkBorder : lightBorder;
    final radius = BorderRadius.circular(10);
    return ThemeData(
      useMaterial3: true,
      // In light mode the primary is the chosen accent itself, so the default stays the brand indigo.
      colorScheme: dark
          ? ColorScheme.fromSeed(seedColor: accent, brightness: brightness, surface: surface)
          : ColorScheme.fromSeed(seedColor: accent, brightness: brightness, surface: surface)
              .copyWith(primary: accent, onPrimary: Colors.white),
      scaffoldBackgroundColor: dark ? darkBackground : lightBackground,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: border)),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: border)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: radius),
        enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: accent, width: 1.6)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: radius)),
    );
  }
}
