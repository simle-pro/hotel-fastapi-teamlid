import 'package:material_ui/material_ui.dart';

/// Фирменные цвета, одинаковые в обеих темах.
abstract final class AppColors {
  static const yellow = Color(0xFFFFDD2D);
  static const green = Color(0xFF3FB984);
  static const red = Color(0xFFE5484D);

  /// Тёмный текст поверх жёлтого и белых «таблеток» — в любой теме.
  static const onYellow = Color(0xFF21201F);

  /// Градиент баннеров — как на странице скачивания сайта.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFFEC8A), yellow, Color(0xFFF5C800)],
    stops: [0, 0.48, 1],
  );

  /// Второстепенный текст на жёлтом баннере.
  static const onYellowSoft = Color(0xFF3D3510);
}

/// Цвета, которые зависят от темы. Берутся через `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.ink,
    required this.onInk,
    required this.surface,
    required this.gray,
    required this.gray2,
    required this.textSecondary,
    required this.yellowSoft,
    required this.border,
  });

  /// Основной текст и «сильные» элементы (активный чип, кнопка «Найти»).
  final Color ink;

  /// Текст на фоне [ink].
  final Color onInk;

  /// Фон экранов, карточек, панели вкладок.
  final Color surface;

  /// Второстепенные поверхности: поля, плитки номеров, чипы.
  final Color gray;
  final Color gray2;
  final Color textSecondary;

  /// Фон выбранного номера и подсказки о датах.
  final Color yellowSoft;
  final Color border;

  static const light = AppPalette(
    ink: Color(0xFF21201F),
    onInk: Colors.white,
    surface: Colors.white,
    gray: Color(0xFFF5F4F2),
    gray2: Color(0xFFEBEAE7),
    textSecondary: Color(0xFF8C8984),
    yellowSoft: Color(0xFFFFFBE0),
    border: Color(0xFFDBDBDB),
  );

  static const dark = AppPalette(
    ink: Color(0xFFF2F1EF),
    onInk: Color(0xFF1A1918),
    surface: Color(0xFF1A1918),
    gray: Color(0xFF262523),
    gray2: Color(0xFF33312F),
    textSecondary: Color(0xFFA5A29E),
    yellowSoft: Color(0xFF332C08),
    border: Color(0xFF2E2D2B),
  );

  @override
  AppPalette copyWith({
    Color? ink,
    Color? onInk,
    Color? surface,
    Color? gray,
    Color? gray2,
    Color? textSecondary,
    Color? yellowSoft,
    Color? border,
  }) => AppPalette(
    ink: ink ?? this.ink,
    onInk: onInk ?? this.onInk,
    surface: surface ?? this.surface,
    gray: gray ?? this.gray,
    gray2: gray2 ?? this.gray2,
    textSecondary: textSecondary ?? this.textSecondary,
    yellowSoft: yellowSoft ?? this.yellowSoft,
    border: border ?? this.border,
  );

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) return this;
    return AppPalette(
      ink: Color.lerp(ink, other.ink, t)!,
      onInk: Color.lerp(onInk, other.onInk, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      gray: Color.lerp(gray, other.gray, t)!,
      gray2: Color.lerp(gray2, other.gray2, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      yellowSoft: Color.lerp(yellowSoft, other.yellowSoft, t)!,
      border: Color.lerp(border, other.border, t)!,
    );
  }
}

extension AppPaletteContext on BuildContext {
  /// Палитра текущей темы (светлой или тёмной).
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

/// Тема в духе Яндекс Еды: жёлтый акцент, крупные скругления. [brightness] — светлая или тёмная.
ThemeData buildTheme([Brightness brightness = Brightness.light]) {
  final isDark = brightness == Brightness.dark;
  final p = isDark ? AppPalette.dark : AppPalette.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.yellow,
    brightness: brightness,
    primary: AppColors.yellow,
    onPrimary: AppColors.onYellow,
    secondary: p.ink,
    onSecondary: p.onInk,
    surface: p.surface,
    onSurface: p.ink,
    error: AppColors.red,
  );

  final radius = BorderRadius.circular(16);
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.surface,
    extensions: [p],
  );

  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: p.ink, displayColor: p.ink)
        .copyWith(
          headlineLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1, color: p.ink),
          headlineMedium: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.15, color: p.ink),
          titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.ink),
          titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.ink),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.surface,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.yellow,
        foregroundColor: AppColors.onYellow,
        disabledBackgroundColor: p.gray2,
        disabledForegroundColor: p.textSecondary,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.ink,
        backgroundColor: p.gray,
        side: BorderSide.none,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.ink,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.gray,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: p.ink, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: AppColors.red, width: 1.2),
      ),
      hintStyle: TextStyle(color: p.textSecondary),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: AppColors.yellow,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.ink)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(color: p.onInk),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    dividerTheme: DividerThemeData(color: p.gray2, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.surface),
    datePickerTheme: DatePickerThemeData(backgroundColor: p.surface),
  );
}
