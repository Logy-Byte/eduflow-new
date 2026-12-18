import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppConstants {
  static const String appName = 'EduFlow';
  static const String tagline = 'Next-Gen School & University Management OS';

  // Base API configuration (port 8020 for EduFlow)
  static const String baseDomain = 'eduflow.logybyte.in';
  static const String productionApiUrl = 'https://api.eduflow.logybyte.in/api';

  static const Set<String> reservedSubdomains = {
    'www',
    'api',
    'app',
    'admin',
    'root',
    'mail',
    'smtp',
    'ftp',
    'cdn',
    'static',
    'assets',
    'docs',
    'status',
    'support',
    'eduflow',
    'onboarding',
  };

  @visibleForTesting
  static String? webHostOverride;

  static String get currentWebHost {
    final raw = webHostOverride ?? (kIsWeb ? Uri.base.host : '');
    var host = raw.trim().toLowerCase().split(':').first;
    while (host.endsWith('.')) {
      host = host.substring(0, host.length - 1);
    }
    return host;
  }

  static String? get detectedSubdomainFromHost {
    final host = currentWebHost;
    if (host.isEmpty) return null;
    final suffix = '.$baseDomain';
    if (!host.endsWith(suffix)) return null;
    final sub = host.substring(0, host.length - suffix.length);
    if (sub.isEmpty || sub.contains('.') || reservedSubdomains.contains(sub)) {
      return null;
    }
    return sub;
  }

  static String? get detectedCustomDomainFromHost {
    final host = currentWebHost;
    if (host.isEmpty ||
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == baseDomain ||
        host == 'www.$baseDomain' ||
        host.endsWith('.$baseDomain') ||
        RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(host)) {
      return null;
    }
    return host;
  }

  /// True when the web app was opened directly from an institution's custom domain or subdomain.
  static bool get isTenantScopedDomain =>
      detectedCustomDomainFromHost != null || detectedSubdomainFromHost != null;

  static String get apiBaseUrl {
    const envUrl = String.fromEnvironment('API_BASE_URL');
    if (envUrl.isNotEmpty) return envUrl;
    if (kReleaseMode) {
      return productionApiUrl;
    }
    if (kIsWeb) {
      return '/api';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Physical Android devices cannot reach the developer machine via 10.0.2.2.
      // Use the deployed API by default; set API_BASE_URL for local development.
      return productionApiUrl;
    }
    return 'http://localhost:8020/api';
  }

  // Educational Brand Palette (EduFlow Purple & Indigo as per Figma design)
  static const Color primaryIndigo = Color(0xFF5B45E0);
  static const Color primaryDark = Color(0xFF4330B8);
  static const Color primaryLight = Color(0xFFF0EEFE);
  static const Color accentEmerald = Color(0xFF10B981);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentRose = Color(0xFFEF4444);

  // Surfaces & Backgrounds
  static const Color lightBackground = Color(0xFFF6F8FE);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFEAE8F5);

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
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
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
          ? ColorScheme.fromSeed(
              seedColor: accent, brightness: brightness, surface: surface)
          : ColorScheme.fromSeed(
                  seedColor: accent, brightness: brightness, surface: surface)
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
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: border)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: border, width: 1.2)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: accent, width: 1.8)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: accentRose, width: 1.2)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: accentRose, width: 1.8)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        labelStyle: TextStyle(
          fontSize: 14,
          color: dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 6,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 4,
        focusElevation: 6,
        hoverElevation: 6,
        highlightElevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        extendedTextStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          letterSpacing: 0.2,
        ),
      ),
      listTileTheme: ListTileThemeData(
          shape: RoundedRectangleBorder(borderRadius: radius)),
    );
  }
}
