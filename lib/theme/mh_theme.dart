import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'mh_farben.dart';
import 'mh_typo.dart';

export 'mh_farben.dart';
export 'mh_typo.dart';

/// Maße von „Minze & Honig“ (Guide Abschnitt 4 und 5), aus
/// `DesignGuide/tokens/design-tokens.json`.
abstract final class Mh {
  // Radien
  static const double radiusSm = 6;
  static const double radiusMd = 10;
  static const double radiusLg = 14;
  static const double radiusXl = 20;

  // 4er-Raster
  static const double abstand1 = 4;
  static const double abstand2 = 8;
  static const double abstand3 = 12;
  static const double abstand4 = 16;
  static const double abstand5 = 20;
  static const double abstand6 = 24;
  static const double abstand8 = 32;
  static const double abstand12 = 48;

  /// Seitenrand auf dem Handy.
  static const double rand = 16;

  /// Kleinste Tippfläche.
  static const double touch = 48;

  /// Sichtbare Höhe kleiner Knöpfe; die Tippfläche bleibt [touch].
  static const double knopfKlein = 36;

  /// Breiter wird der Inhalt auch auf Tablets nicht.
  static const double breiteApp = 640;

  // Symbolgrößen
  static const double symbolKlein = 16;
  static const double symbol = 20;
  static const double symbolGross = 24;

  /// Haarlinie.
  static const double linie = 1;
}

/// Zugriff auf die Rollen-Farben: `context.mh.primary`.
extension MhKontext on BuildContext {
  MhFarben get mh => Theme.of(this).extension<MhFarben>() ?? MhFarben.hell;
}

ColorScheme _farbschema(MhFarben f) {
  final MhFarben gegenueber = f.istDunkel ? MhFarben.hell : MhFarben.dunkel;
  return ColorScheme(
    brightness: f.istDunkel ? Brightness.dark : Brightness.light,
    primary: f.primary,
    onPrimary: f.onPrimary,
    primaryContainer: f.selectedBg,
    onPrimaryContainer: f.onSelected,
    inversePrimary: gegenueber.primary,
    secondary: f.link,
    onSecondary: f.onPrimary,
    secondaryContainer: f.selectedBg,
    onSecondaryContainer: f.onSelected,
    tertiary: f.textPurple,
    onTertiary: f.bg,
    tertiaryContainer: f.tint,
    onTertiaryContainer: f.onTint,
    surface: f.surface,
    onSurface: f.text,
    onSurfaceVariant: f.textSecondary,
    // Keine farbige Tönung erhöhter Flächen.
    surfaceTint: const Color(0x00000000),
    // Toast: dunkel auf hell bzw. hell auf dunkel.
    inverseSurface: f.textStrong,
    onInverseSurface: f.bg,
    error: f.danger,
    onError: f.onDanger,
    errorContainer: f.errorBg,
    onErrorContainer: f.text,
    outline: f.borderStrong,
    outlineVariant: f.border,
    scrim: const Color(0xFF000000),
    shadow: const Color(0xFF000000),
    surfaceBright: f.surface,
    surfaceDim: f.surfaceSubtle,
    surfaceContainerLowest: f.bg,
    surfaceContainerLow: f.surface,
    surfaceContainer: f.surfaceSubtle,
    // Dialoge und Menüs schweben: eigene, neutrale Fläche.
    surfaceContainerHigh: f.surfaceRaised,
    surfaceContainerHighest: f.surfaceSubtle,
  );
}

TextTheme _textTheme(MhFarben f) => const TextTheme(
  displayLarge: MhTypo.display,
  displayMedium: MhTypo.display,
  displaySmall: MhTypo.display,
  headlineLarge: MhTypo.display,
  headlineMedium: MhTypo.h1,
  headlineSmall: MhTypo.h2,
  titleLarge: MhTypo.h2,
  titleMedium: MhTypo.h3,
  titleSmall: MhTypo.label,
  bodyLarge: MhTypo.body,
  bodyMedium: MhTypo.small,
  bodySmall: MhTypo.marke,
  labelLarge: MhTypo.knopf,
  labelMedium: MhTypo.label,
  labelSmall: MhTypo.caption,
).apply(bodyColor: f.text, displayColor: f.textStrong);

/// Theme der App für hell oder dunkel. Die App folgt der Systemeinstellung;
/// dynamische Farben des Systems bleiben aus, sonst überschriebe es die
/// Markenfarben.
ThemeData mhTheme(Brightness modus) {
  final MhFarben f = modus == Brightness.dark ? MhFarben.dunkel : MhFarben.hell;
  final ColorScheme schema = _farbschema(f);
  final TextTheme texte = _textTheme(f);
  final RoundedRectangleBorder knopfForm = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Mh.radiusMd),
  );
  OutlineInputBorder feldRand(Color farbe, [double breite = Mh.linie]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Mh.radiusMd),
        borderSide: BorderSide(color: farbe, width: breite),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: modus,
    colorScheme: schema,
    extensions: <ThemeExtension<dynamic>>[f],
    fontFamily: MhTypo.familie,
    textTheme: texte,
    scaffoldBackgroundColor: f.bg,
    canvasColor: f.bg,
    dividerColor: f.border,
    splashFactory: InkRipple.splashFactory,
    // Symbole ohne eigene Farbe stehen in Textfarbe.
    iconTheme: IconThemeData(color: f.text, size: Mh.symbol),
    dividerTheme: DividerThemeData(
      color: f.border,
      thickness: Mh.linie,
      space: Mh.linie,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: f.bg,
      foregroundColor: f.textStrong,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: MhTypo.h2.copyWith(color: f.textStrong),
      systemOverlayStyle: f.istDunkel
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: f.primary,
        foregroundColor: f.onPrimary,
        disabledBackgroundColor: f.surfaceSubtle,
        disabledForegroundColor: f.textDisabled,
        textStyle: MhTypo.knopf,
        shape: knopfForm,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: f.textStrong,
        disabledForegroundColor: f.textDisabled,
        side: BorderSide(color: f.borderStrong),
        textStyle: MhTypo.knopf,
        shape: knopfForm,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: f.link,
        disabledForegroundColor: f.textDisabled,
        textStyle: MhTypo.knopf,
        shape: knopfForm,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: f.fieldBg,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Mh.abstand3,
        vertical: Mh.abstand3,
      ),
      hintStyle: MhTypo.body.copyWith(color: f.textTertiary),
      helperStyle: MhTypo.small.copyWith(color: f.textSecondary),
      errorStyle: MhTypo.small.copyWith(color: f.errorFg),
      helperMaxLines: 4,
      errorMaxLines: 4,
      border: feldRand(f.borderStrong),
      enabledBorder: feldRand(f.borderStrong),
      disabledBorder: feldRand(f.border),
      focusedBorder: feldRand(f.focusRing, 2),
      errorBorder: feldRand(f.danger),
      focusedErrorBorder: feldRand(f.danger, 2),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: f.primary,
      selectionColor: f.selectedBg,
      selectionHandleColor: f.primary,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: f.textStrong,
      contentTextStyle: MhTypo.small.copyWith(color: f.bg),
      actionTextColor: f.bg,
      behavior: SnackBarBehavior.floating,
      elevation: f.istDunkel ? 0 : 3,
      shape: knopfForm,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: f.surfaceRaised,
      surfaceTintColor: const Color(0x00000000),
      titleTextStyle: MhTypo.h2.copyWith(color: f.textStrong),
      contentTextStyle: MhTypo.body.copyWith(color: f.text),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Mh.radiusXl),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: f.surfaceRaised,
      surfaceTintColor: const Color(0x00000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Mh.radiusXl),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: f.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Mh.radiusXl),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (Set<WidgetState> lage) =>
            lage.contains(WidgetState.selected) ? f.onPrimary : f.textTertiary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (Set<WidgetState> lage) =>
            lage.contains(WidgetState.selected) ? f.primary : f.surfaceSubtle,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (Set<WidgetState> lage) => lage.contains(WidgetState.selected)
            ? const Color(0x00000000)
            : f.borderStrong,
      ),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (Set<WidgetState> lage) =>
            lage.contains(WidgetState.selected) ? f.primary : f.textTertiary,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: f.primary,
      linearTrackColor: f.dataTrack,
    ),
  );
}
