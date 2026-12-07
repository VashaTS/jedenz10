// ===============================
//  file: lib/theme/app_theme.dart
// ===============================
//
// Single source of truth for the look of the app: a TV quiz-show studio –
// deep navy / indigo backdrop, gold and electric-blue accents, soft glow.
// Screens should take colours and text styles from `Theme.of(context)` and
// the [Studio] extension below instead of hard-coding them.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Raw palette. Use through [AppTheme] / [Studio]; avoid in screens.
abstract final class Palette {
  // backdrop
  static const night0 = Color(0xFF070B24);
  static const night1 = Color(0xFF0E1540);
  static const night2 = Color(0xFF1B1559);

  // surfaces (dark)
  static const card = Color(0xFF151D4F);
  static const cardHigh = Color(0xFF1E2862);
  static const outline = Color(0xFF3A4799);

  // accents
  static const gold = Color(0xFFFFC83D);
  static const goldDeep = Color(0xFFFF9F1C);
  static const electric = Color(0xFF4C8DFF);
  static const violet = Color(0xFF8B6CFF);

  // feedback
  static const good = Color(0xFF34E0A1);
  static const bad = Color(0xFFFF5D73);

  // text (dark)
  static const text = Color(0xFFF3F5FF);
  static const textMuted = Color(0xFFB3BBE8);
}

/// Spacing / radius scale.
abstract final class Gap {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class Radii {
  static const double s = 12;
  static const double m = 16;
  static const double l = 22;
  static const double pill = 999;
}

/// Studio-specific tokens that do not fit into [ColorScheme].
@immutable
class Studio extends ThemeExtension<Studio> {
  final List<Color> backdrop;
  final Color card;
  final Color cardHigh;
  final Color border;
  final Color gold;
  final Color good;
  final Color bad;
  final Color ctaText;
  final List<Color> cta;
  final Color glow;
  final bool dark;

  const Studio({
    required this.backdrop,
    required this.card,
    required this.cardHigh,
    required this.border,
    required this.gold,
    required this.good,
    required this.bad,
    required this.cta,
    required this.ctaText,
    required this.glow,
    required this.dark,
  });

  static const darkTokens = Studio(
    backdrop: [Palette.night0, Palette.night1, Palette.night2],
    card: Palette.card,
    cardHigh: Palette.cardHigh,
    border: Color(0xFF2C3880),
    gold: Palette.gold,
    good: Palette.good,
    bad: Palette.bad,
    cta: [Color(0xFFFFD75E), Color(0xFFFFB020)],
    ctaText: Color(0xFF1A1300),
    glow: Color(0x664C8DFF),
    dark: true,
  );

  static const lightTokens = Studio(
    backdrop: [Color(0xFFF4F6FF), Color(0xFFE9EDFF), Color(0xFFDDE3FF)],
    card: Color(0xFFFFFFFF),
    cardHigh: Color(0xFFF1F4FF),
    border: Color(0xFFCBD3F5),
    gold: Color(0xFF9A6200), // darker gold: readable on white
    good: Color(0xFF087A53),
    bad: Color(0xFFC62840),
    cta: [Color(0xFF2F5BF0), Color(0xFF1F3FC0)],
    ctaText: Color(0xFFFFFFFF),
    glow: Color(0x333A6BFF),
    dark: false,
  );

  @override
  Studio copyWith() => this;

  @override
  Studio lerp(ThemeExtension<Studio>? other, double t) => t < 0.5 ? this : (other as Studio? ?? this);
}

extension StudioContext on BuildContext {
  Studio get studio => Theme.of(this).extension<Studio>()!;
}

abstract final class AppTheme {
  static const fontFamily = 'Montserrat';

  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get light => _build(Brightness.light);

  static SystemUiOverlayStyle overlayFor(bool isDark) => SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarContrastEnforced: false,
      );

  static ThemeData _build(Brightness b) {
    final isDark = b == Brightness.dark;
    final s = isDark ? Studio.darkTokens : Studio.lightTokens;

    final scheme = isDark
        ? ColorScheme(
            brightness: b,
            primary: Palette.gold,
            onPrimary: const Color(0xFF1A1300),
            primaryContainer: const Color(0xFF3A2D05),
            onPrimaryContainer: const Color(0xFFFFE6A3),
            secondary: Palette.electric,
            onSecondary: const Color(0xFF04112E),
            secondaryContainer: const Color(0xFF1B3A7D),
            onSecondaryContainer: const Color(0xFFD6E4FF),
            tertiary: Palette.violet,
            onTertiary: const Color(0xFF12073D),
            error: Palette.bad,
            onError: const Color(0xFF3A0610),
            errorContainer: const Color(0xFF5A1626),
            onErrorContainer: const Color(0xFFFFD9DE),
            surface: Palette.card,
            onSurface: Palette.text,
            onSurfaceVariant: Palette.textMuted,
            surfaceContainerLowest: Palette.night0,
            surfaceContainerLow: const Color(0xFF111846),
            surfaceContainer: Palette.card,
            surfaceContainerHigh: Palette.cardHigh,
            surfaceContainerHighest: const Color(0xFF283370),
            outline: const Color(0xFF6F7BC4),
            outlineVariant: const Color(0xFF2C3880),
            inverseSurface: Palette.text,
            onInverseSurface: Palette.night0,
            inversePrimary: const Color(0xFF7A5600),
            shadow: Colors.black,
            scrim: Colors.black,
          )
        : ColorScheme(
            brightness: b,
            primary: const Color(0xFF2347D8),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFDCE4FF),
            onPrimaryContainer: const Color(0xFF0B1E70),
            secondary: const Color(0xFF5B3FD6),
            onSecondary: Colors.white,
            secondaryContainer: const Color(0xFFE6E0FF),
            onSecondaryContainer: const Color(0xFF22126B),
            tertiary: const Color(0xFF9A6200),
            onTertiary: Colors.white,
            error: const Color(0xFFC62840),
            onError: Colors.white,
            errorContainer: const Color(0xFFFFDADF),
            onErrorContainer: const Color(0xFF5A0B18),
            surface: Colors.white,
            onSurface: const Color(0xFF111A47),
            onSurfaceVariant: const Color(0xFF4A5486),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFF7F8FF),
            surfaceContainer: Colors.white,
            surfaceContainerHigh: const Color(0xFFF1F4FF),
            surfaceContainerHighest: const Color(0xFFE4E9FF),
            outline: const Color(0xFF6F7AB0),
            outlineVariant: const Color(0xFFCBD3F5),
            inverseSurface: const Color(0xFF111A47),
            onInverseSurface: Colors.white,
            inversePrimary: Palette.gold,
            shadow: const Color(0xFF1B2570),
            scrim: Colors.black,
          );

    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      fontFamily: fontFamily,
      visualDensity: VisualDensity.standard,
    );

    final textTheme = _textTheme(base.textTheme, scheme);
    final borderRadius = BorderRadius.circular(Radii.m);

    OutlineInputBorder inputBorder(Color c, [double w = 1.2]) =>
        OutlineInputBorder(borderRadius: borderRadius, borderSide: BorderSide(color: c, width: w));

    return base.copyWith(
      textTheme: textTheme,
      scaffoldBackgroundColor: s.backdrop.first,
      canvasColor: s.cardHigh,
      extensions: [s],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: overlayFor(isDark),
      ),
      cardTheme: CardThemeData(
        color: s.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.l),
          side: BorderSide(color: s.border),
        ),
      ),
      dividerTheme: DividerThemeData(color: s.border, space: 1, thickness: 1),
      iconTheme: IconThemeData(color: scheme.onSurface),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: scheme.onSurface,
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: 2),
        shape: RoundedRectangleBorder(borderRadius: borderRadius),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) {
          if (st.contains(WidgetState.disabled)) return scheme.onSurface.withValues(alpha: 0.38);
          return st.contains(WidgetState.selected) ? scheme.onPrimary : scheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((st) {
          if (st.contains(WidgetState.disabled)) return scheme.onSurface.withValues(alpha: 0.12);
          return st.contains(WidgetState.selected) ? scheme.primary : s.cardHigh;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((st) {
          if (st.contains(WidgetState.disabled)) return Colors.transparent;
          return st.contains(WidgetState.selected) ? Colors.transparent : scheme.outline;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.outline, width: 1.6),
        fillColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.selected) ? scheme.primary : Colors.transparent),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: s.dark ? Colors.white.withValues(alpha: 0.06) : s.cardHigh,
        contentPadding: const EdgeInsets.symmetric(horizontal: Gap.l, vertical: Gap.m + 2),
        labelStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        hintStyle: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
        floatingLabelStyle: textTheme.bodySmall?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
        border: inputBorder(s.border),
        enabledBorder: inputBorder(s.border),
        focusedBorder: inputBorder(scheme.primary, 2),
        errorBorder: inputBorder(scheme.error),
        focusedErrorBorder: inputBorder(scheme.error, 2),
        disabledBorder: inputBorder(s.border.withValues(alpha: 0.5)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: _filled(scheme, textTheme)),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _filled(scheme, textTheme)),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: Gap.l + 2, vertical: Gap.m),
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
          side: BorderSide(color: scheme.outline.withValues(alpha: 0.8), width: 1.2),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: s.dark ? scheme.primary : scheme.primary,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: scheme.onSurface),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        extendedTextStyle: textTheme.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: s.cardHigh,
        side: BorderSide(color: s.border),
        labelStyle: textTheme.labelMedium,
        shape: const StadiumBorder(),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        dividerColor: s.border,
        labelStyle: textTheme.labelLarge,
        unselectedLabelStyle: textTheme.labelLarge,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: s.dark ? const Color(0xFF18215A) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.l + 4),
          side: BorderSide(color: s.border),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: s.cardHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: borderRadius,
          side: BorderSide(color: s.border),
        ),
        textStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: s.cardHigh,
        contentTextStyle: textTheme.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: borderRadius),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: s.dark ? Colors.white.withValues(alpha: 0.12) : s.border,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 8,
      ),
      dropdownMenuTheme: DropdownMenuThemeData(textStyle: textTheme.bodyMedium),
    );
  }

  static ButtonStyle _filled(ColorScheme scheme, TextTheme t) => FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
        disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: Gap.xl - 4, vertical: Gap.m),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.m)),
        textStyle: t.labelLarge,
        elevation: 0,
      );

  static TextTheme _textTheme(TextTheme base, ColorScheme c) {
    TextStyle s(double size, FontWeight w, {double? h, double ls = 0, Color? color}) => TextStyle(
          fontFamily: fontFamily,
          fontSize: size,
          fontWeight: w,
          height: h,
          letterSpacing: ls,
          color: color ?? c.onSurface,
        );
    return base.copyWith(
      displayLarge: s(48, FontWeight.w800, h: 1.1),
      displayMedium: s(40, FontWeight.w800, h: 1.1),
      displaySmall: s(32, FontWeight.w800, h: 1.15),
      headlineLarge: s(30, FontWeight.w800, h: 1.2),
      headlineMedium: s(26, FontWeight.w700, h: 1.25),
      headlineSmall: s(22, FontWeight.w700, h: 1.3),
      titleLarge: s(20, FontWeight.w700, h: 1.25),
      titleMedium: s(16, FontWeight.w600, h: 1.3),
      titleSmall: s(14, FontWeight.w600, h: 1.3),
      bodyLarge: s(16, FontWeight.w400, h: 1.45),
      bodyMedium: s(14, FontWeight.w400, h: 1.45),
      bodySmall: s(12.5, FontWeight.w400, h: 1.4, color: c.onSurfaceVariant),
      labelLarge: s(15, FontWeight.w700, ls: 0.2),
      labelMedium: s(13, FontWeight.w600, ls: 0.2),
      labelSmall: s(11.5, FontWeight.w600, ls: 0.4, color: c.onSurfaceVariant),
    );
  }
}
