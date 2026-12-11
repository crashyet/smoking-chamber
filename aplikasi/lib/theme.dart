import 'package:material_ui/material_ui.dart';

/// Warna merek SmokeMon (dari SmokeMon_logo_gelap.png), dipetakan ke
/// peran warna desain Stitch.
class AppColors {
  // Warna asli logo
  static const brandDark = Color(0xFF0E3B4A); // latar logo
  static const brandPanel = Color(0xFF125160); // panel ikon
  static const brandOrange = Color(0xFFE0702B); // "Mon"
  static const brandCyan = Color(0xFF9FE3E0); // tagline & sinyal
  static const brandFrame = Color(0xFFEAF6F6); // bingkai ruang asap

  // Peran warna UI
  static const primary = brandDark;
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = brandPanel;
  // Oranye merek yang digelapkan agar teks tetap terbaca di latar putih.
  static const secondary = Color(0xFFB04E17);
  static const onSecondary = Color(0xFFFFFFFF);
  static const success = Color(0xFF2E8B57);
  static const error = Color(0xFFBA1A1A);
  static const onError = Color(0xFFFFFFFF);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);
  static const surface = Color(0xFFF5F9F9);
  static const surfaceLowest = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFEDF4F4);
  static const surfaceContainer = Color(0xFFE6EFEF);
  static const surfaceHigh = Color(0xFFDFE9EA);
  static const surfaceHighest = Color(0xFFD9E4E5);
  static const onSurface = Color(0xFF10262D);
  static const surfaceVariant = Color(0xFFD5EEED);
  static const onSurfaceVariant = Color(0xFF3D5459);
  static const outline = Color(0xFF6A8086);
  static const outlineVariant = Color(0xFFBBCBCE);
}

/// Jarak standar.
class Gap {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const page = 16.0;
}

class Radii {
  static const sm = 8.0;
  static const md = 12.0;
}

/// Tipografi: satu keluarga font, angka memakai figur tabular agar tidak
/// "melompat" saat nilainya berubah.
class AppText {
  static TextStyle _t(
    double size,
    double height,
    FontWeight w, [
    double ls = 0,
  ]) => TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontSize: size,
    height: height / size,
    fontWeight: w,
    letterSpacing: ls,
  );

  static const _tab = [FontFeature.tabularFigures()];

  static final title = _t(17, 24, FontWeight.w600);
  static final subtitle = _t(15, 20, FontWeight.w600);
  static final body = _t(14, 20, FontWeight.w400);
  static final small = _t(12, 16, FontWeight.w400);
  static final label = _t(13, 18, FontWeight.w500);
  static final section = _t(13, 18, FontWeight.w600, 0.2);

  static final readout = _t(
    40,
    44,
    FontWeight.w600,
    -1,
  ).copyWith(fontFeatures: _tab);
  static final value = _t(
    22,
    28,
    FontWeight.w600,
    -0.3,
  ).copyWith(fontFeatures: _tab);
  static final valueSm = _t(
    15,
    20,
    FontWeight.w600,
  ).copyWith(fontFeatures: _tab);
  static final time = _t(12, 16, FontWeight.w500).copyWith(fontFeatures: _tab);
}

ThemeData buildTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.brandDark,
        brightness: Brightness.light,
      ).copyWith(
        primary: AppColors.primary,
        onPrimary: AppColors.onPrimary,
        primaryContainer: AppColors.surfaceVariant,
        onPrimaryContainer: AppColors.primary,
        secondary: AppColors.secondary,
        onSecondary: AppColors.onSecondary,
        secondaryContainer: AppColors.surfaceVariant,
        onSecondaryContainer: AppColors.primary,
        error: AppColors.error,
        errorContainer: AppColors.errorContainer,
        onErrorContainer: AppColors.onErrorContainer,
        surface: AppColors.surface,
        onSurface: AppColors.onSurface,
        onSurfaceVariant: AppColors.onSurfaceVariant,
        surfaceContainerLowest: AppColors.surfaceLowest,
        surfaceContainerLow: AppColors.surfaceLow,
        surfaceContainer: AppColors.surfaceContainer,
        surfaceContainerHigh: AppColors.surfaceHigh,
        surfaceContainerHighest: AppColors.surfaceHighest,
        outline: AppColors.outline,
        outlineVariant: AppColors.outlineVariant,
      );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Radii.sm),
  );
  const buttonSize = Size(0, 48);

  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'PlusJakartaSans',
    scaffoldBackgroundColor: AppColors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      titleTextStyle: AppText.title.copyWith(color: AppColors.onSurface),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surfaceLowest,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: const BorderSide(color: AppColors.outlineVariant, width: 0.6),
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.surfaceHigh,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surfaceLowest,
      indicatorColor: AppColors.surfaceVariant,
      height: 68,
      labelTextStyle: WidgetStatePropertyAll(
        AppText.small.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: buttonSize,
        shape: shape,
        textStyle: AppText.subtitle,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: shape,
        textStyle: AppText.subtitle,
        side: const BorderSide(color: AppColors.outlineVariant),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: shape,
      side: const BorderSide(color: AppColors.outlineVariant),
      labelStyle: AppText.label.copyWith(color: AppColors.onSurface),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: Gap.page),
      titleTextStyle: AppText.body.copyWith(
        color: AppColors.onSurface,
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: AppText.small.copyWith(
        color: AppColors.onSurfaceVariant,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        shape: shape,
        textStyle: AppText.label,
        side: const BorderSide(color: AppColors.outlineVariant),
        selectedBackgroundColor: AppColors.surfaceVariant,
        selectedForegroundColor: AppColors.primary,
      ),
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 4,
      inactiveTrackColor: AppColors.surfaceHighest,
    ),
  );
}

/// Format angka gaya Indonesia: 1450 -> "1.450".
String fmtNum(int v) =>
    v.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

String fmtRpm(int v) => '${fmtNum(v)} rpm';
