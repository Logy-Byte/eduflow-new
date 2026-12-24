import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../widgets/eduflow_motion.dart';

class AppConstants {
  static const String appName = 'EduFlow';
  static const String uiFontFamily = 'Nunito';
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

  // EduFlow brand: precise blue, neutral surfaces, and semantic status colors.
  static const Color primaryIndigo = Color(0xFF1756C3);
  static const Color primaryDark = Color(0xFF1447A6);
  static const Color primaryLight = Color(0xFFE8F0FC);
  static const Color accentEmerald = Color(0xFF10B981);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentRose = Color(0xFFEF4444);

  // Golden-ratio visual hierarchy: dominant calm neutrals, supporting tints,
  // and a deliberately small saturated accent budget. These proportions
  // guide design, not a promise of pixel-perfect coverage per screen.
  static const double goldenNeutralShare = .618;
  static const double goldenSupportShare = .236;
  static const double goldenAccentShare = .146;
  static const double goldenAngle = 137.507764;
  static const Color supportingBlueGrayLight = Color(0xFFB1C3D6);
  static const Color supportingBlueGrayDark = Color(0xFF536D88);

  /// Golden-angle stops 4 and 5 from the brand blue provide a warm amber
  /// counterpoint and a cool teal; semantic success/error remain separate.
  static Color goldenHarmonic(int step, {required bool dark}) {
    final hue =
        (HSLColor.fromColor(primaryIndigo).hue + step * goldenAngle) % 360;
    return HSLColor.fromAHSL(
            1, hue, step == 4 ? .64 : .55, dark ? (step == 4 ? .70 : .66) : .30)
        .toColor();
  }

  static double contrastRatio(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    final high = x > y ? x : y, low = x > y ? y : x;
    return (high + .05) / (low + .05);
  }

  /// Preserve the chosen hue and store its original swatch; only adjust
  /// the displayed tone when needed for readable text on its surface.
  static Color _readableTone(Color color, Color background,
      {required bool dark}) {
    final target = dark ? Colors.white : Colors.black;
    for (var i = 0; i <= 40; i++) {
      final candidate = Color.lerp(color, target, i / 40)!;
      if (contrastRatio(candidate, background) >= 4.5) return candidate;
    }
    return target;
  }

  static Color _solidInk(Color background) =>
      contrastRatio(Colors.white, background) >=
              contrastRatio(Colors.black, background)
          ? Colors.white
          : Colors.black;

  // Surfaces & Backgrounds
  static const Color lightBackground = Color(0xFFF7F9FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE0E7EF);

  static const Color darkBackground = Color(0xFF111820);
  static const Color darkSurface = Color(0xFF1B242E);
  static const Color darkBorder = Color(0xFF34404B);
  static const Color darkSlate = Color(0xFF1B242E);

  /// Golden-angle wheel starting from the original EduFlow blue. Balanced,
  /// saturated tones are the options; the semantic color palette is independent.
  static final List<Color> accentChoices = List.unmodifiable([
    primaryIndigo,
    for (var step = 1; step <= 5; step++)
      HSLColor.fromAHSL(
        1,
        (HSLColor.fromColor(primaryIndigo).hue + goldenAngle * step) % 360,
        step == 4 ? .67 : .52,
        .42,
      ).toColor(),
  ]);
  static const List<String> accentChoiceNames = [
    'Blue',
    'Rose',
    'Green',
    'Violet',
    'Amber',
    'Teal',
  ];

  /// Only opaque RGB colors are valid theme accents; partial transparency
  /// would make the contrast dependent on an unknown backdrop.
  static bool isValidAccent(Color color) => color.toARGB32() >> 24 == 0xff;

  static String accentHex(Color color) =>
      '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static Color? parseAccentHex(String input) {
    var hex = input.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$').hasMatch(hex)) {
      return null;
    }
    if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
    return Color(0xff000000 | int.parse(hex, radix: 16));
  }

  /// A darker shade of [c] for gradients and pressed states.
  static Color darken(Color c, [double amount = 0.12]) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  static ThemeData get lightTheme => themeFor(primaryIndigo, Brightness.light);
  static ThemeData get darkTheme => themeFor(primaryIndigo, Brightness.dark);

  // ThemeData and ColorScheme.fromSeed are relatively expensive. Retain only
  // a small number of immutable themes so unrelated auth/provider refreshes
  // reuse the same instance instead of rebuilding the entire theme each time.
  static final Map<(int, Brightness), ThemeData> _themeCache = {};
  static ThemeData themeFor(Color accent, Brightness brightness) {
    final key = (accent.toARGB32(), brightness);
    final cached = _themeCache.remove(key);
    if (cached != null) {
      _themeCache[key] = cached;
      return cached;
    }
    final theme = _buildTheme(accent, brightness);
    if (_themeCache.length >= 12) _themeCache.remove(_themeCache.keys.first);
    _themeCache[key] = theme;
    return theme;
  }

  static ThemeData _buildTheme(Color accent, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final surface = dark ? darkSurface : lightSurface;
    final border = dark ? darkBorder : lightBorder;
    final radius = BorderRadius.circular(10);
    final supporting = dark ? supportingBlueGrayDark : supportingBlueGrayLight;
    Color shade(double amount) => Color.lerp(surface, supporting, amount)!;
    // Neutral/blue-gray supporting surfaces remain independent of the user's
    // accent choice; switching accent does not recolor every card.
    final highest = shade(goldenSupportShare);
    final primaryRaw = dark ? Color.lerp(accent, Colors.white, .42)! : accent;
    final primary = _readableTone(primaryRaw, highest, dark: dark);
    final secondary =
        _readableTone(goldenHarmonic(5, dark: dark), highest, dark: dark);
    final tertiary =
        _readableTone(goldenHarmonic(4, dark: dark), highest, dark: dark);
    Color container(Color hue) => Color.lerp(surface, hue, goldenAccentShare)!;
    Color fixed(Color hue, [double amount = goldenAccentShare]) =>
        Color.lerp(lightSurface, hue, amount)!;
    final primaryContainer = container(primary);
    final secondaryContainer = container(secondary);
    final tertiaryContainer = container(tertiary);
    final error = dark ? const Color(0xFFFFB4AB) : const Color(0xFFB42318);
    final errorContainer = container(error);
    final primaryFixed = fixed(accent);
    final secondaryFixed = fixed(goldenHarmonic(5, dark: false));
    final tertiaryFixed = fixed(goldenHarmonic(4, dark: false));
    final inverse = dark ? lightSurface : darkSurface;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      surface: surface,
    ).copyWith(
      primary: primary,
      onPrimary: _solidInk(primary),
      primaryContainer: primaryContainer,
      onPrimaryContainer: _readableTone(primary, primaryContainer, dark: dark),
      primaryFixed: primaryFixed,
      primaryFixedDim: fixed(accent, goldenSupportShare),
      onPrimaryFixed: _solidInk(primaryFixed),
      onPrimaryFixedVariant:
          _readableTone(accent, fixed(accent, goldenSupportShare), dark: false),
      secondary: secondary,
      onSecondary: _solidInk(secondary),
      secondaryContainer: secondaryContainer,
      onSecondaryContainer:
          _readableTone(secondary, secondaryContainer, dark: dark),
      secondaryFixed: secondaryFixed,
      secondaryFixedDim:
          fixed(goldenHarmonic(5, dark: false), goldenSupportShare),
      onSecondaryFixed: _solidInk(secondaryFixed),
      onSecondaryFixedVariant: _readableTone(goldenHarmonic(5, dark: false),
          fixed(goldenHarmonic(5, dark: false), goldenSupportShare),
          dark: false),
      tertiary: tertiary,
      onTertiary: _solidInk(tertiary),
      tertiaryContainer: tertiaryContainer,
      onTertiaryContainer:
          _readableTone(tertiary, tertiaryContainer, dark: dark),
      tertiaryFixed: tertiaryFixed,
      tertiaryFixedDim:
          fixed(goldenHarmonic(4, dark: false), goldenSupportShare),
      onTertiaryFixed: _solidInk(tertiaryFixed),
      onTertiaryFixedVariant: _readableTone(goldenHarmonic(4, dark: false),
          fixed(goldenHarmonic(4, dark: false), goldenSupportShare),
          dark: false),
      error: error,
      onError: _solidInk(error),
      errorContainer: errorContainer,
      onErrorContainer: _readableTone(error, errorContainer, dark: dark),
      surface: surface,
      surfaceDim: dark ? darkBackground : highest,
      surfaceBright: dark ? highest : lightSurface,
      surfaceContainerLowest: dark ? darkBackground : lightSurface,
      surfaceContainerLow: shade(.056),
      surfaceContainer: shade(.090),
      surfaceContainerHigh: shade(goldenAccentShare),
      surfaceContainerHighest: highest,
      onSurface: dark ? const Color(0xFFF1F4F7) : const Color(0xFF152238),
      onSurfaceVariant:
          dark ? const Color(0xFFBFCBD9) : const Color(0xFF495A6C),
      outline: dark ? const Color(0xFF8B9CAC) : const Color(0xFF708095),
      outlineVariant: border,
      inverseSurface: inverse,
      onInverseSurface: _solidInk(inverse),
      inversePrimary: _readableTone(accent, inverse, dark: !dark),
      shadow: const Color(0xFF64748B),
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );
    final typography = Typography.material2021().black.apply(
          fontFamily: uiFontFamily,
          bodyColor: scheme.onSurface,
          displayColor: scheme.onSurface,
        );
    return ThemeData(
      useMaterial3: true,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: EduFlowPageTransitions(),
        TargetPlatform.iOS: EduFlowPageTransitions(),
        TargetPlatform.macOS: EduFlowPageTransitions(),
        TargetPlatform.windows: EduFlowPageTransitions(),
        TargetPlatform.linux: EduFlowPageTransitions(),
        TargetPlatform.fuchsia: EduFlowPageTransitions(),
      }),
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: uiFontFamily,
      textTheme: typography,
      cardColor: surface,
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(2.0),
        radius: const Radius.circular(2),
        thumbColor: WidgetStatePropertyAll(
            scheme.onSurfaceVariant.withValues(alpha: .46)),
      ),
      iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: scheme.primary.withValues(alpha: 0.12),
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
              fontFamily: uiFontFamily,
              fontSize: 11,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w700
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            )),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 22,
              color: states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            )),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: border),
        backgroundColor: surface,
        selectedColor: scheme.primary.withValues(alpha: 0.12),
        labelStyle: TextStyle(
            fontFamily: uiFontFamily,
            color: scheme.onSurface,
            fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFFF1F4F7) : const Color(0xFF152238),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(
            fontFamily: uiFontFamily,
            color: dark ? const Color(0xFF152238) : Colors.white,
            fontSize: 12),
      ),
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
        fillColor: surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: border, width: 1.2)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: scheme.primary, width: 1.8)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: scheme.error, width: 1.2)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: scheme.error, width: 1.8)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        // Native InputDecorator transitions the shared field focus/error
        // style; longer inline errors remain readable at compact widths.
        errorMaxLines: 3,
        helperMaxLines: 3,
        prefixIconColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.error)
                ? scheme.error
                : states.contains(WidgetState.focused)
                    ? scheme.primary
                    : scheme.onSurfaceVariant),
        suffixIconColor: WidgetStateColor.resolveWith(
            (states) => states.contains(WidgetState.error)
                ? scheme.error
                : states.contains(WidgetState.focused)
                    ? scheme.primary
                    : scheme.onSurfaceVariant),
        labelStyle: TextStyle(
          fontFamily: uiFontFamily,
          fontSize: 14,
          color: scheme.onSurfaceVariant,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.zero,
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        elevation: 6,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 4,
        focusElevation: 6,
        hoverElevation: 6,
        highlightElevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        extendedPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        extendedTextStyle: const TextStyle(
          fontFamily: uiFontFamily,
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
