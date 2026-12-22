import 'package:material_ui/material_ui.dart';

/// Tabellenziffern: Zahlen springen nicht, wenn sich ein Wert ändert.
const List<FontFeature> mhTabellenziffern = <FontFeature>[
  FontFeature.tabularFigures(),
];

/// Schriftstile von „Minze & Honig“ (Guide Abschnitt 3): Figtree in den
/// Schnitten 400, 500 und 600. Die Größen wachsen mit der Schriftgröße des
/// Geräts; Farben setzen die Bausteine.
abstract final class MhTypo {
  static const String familie = 'Figtree';

  static const FontWeight normal = FontWeight.w400;
  static const FontWeight mittel = FontWeight.w500;
  static const FontWeight halbfett = FontWeight.w600;

  /// Seitentitel.
  static const TextStyle display = TextStyle(
    fontFamily: familie,
    fontWeight: halbfett,
    fontSize: 30,
    height: 1.15,
    letterSpacing: -0.025 * 30,
  );

  /// Bildschirmtitel, linksbündig.
  static const TextStyle h1 = TextStyle(
    fontFamily: familie,
    fontWeight: halbfett,
    fontSize: 26,
    height: 1.2,
    letterSpacing: -0.015 * 26,
  );

  /// Abschnitte, Titel von Dialogen.
  static const TextStyle h2 = TextStyle(
    fontFamily: familie,
    fontWeight: halbfett,
    fontSize: 19,
    height: 1.3,
    letterSpacing: -0.015 * 19,
  );

  /// Kartentitel.
  static const TextStyle h3 = TextStyle(
    fontFamily: familie,
    fontWeight: halbfett,
    fontSize: 16,
    height: 1.4,
  );

  /// Fließtext.
  static const TextStyle body = TextStyle(
    fontFamily: familie,
    fontWeight: normal,
    fontSize: 16,
    height: 1.55,
  );

  /// Titel von Zeilen: Fließtext in 500.
  static const TextStyle bodyMittel = TextStyle(
    fontFamily: familie,
    fontWeight: mittel,
    fontSize: 16,
    height: 1.55,
  );

  /// Feldlabels.
  static const TextStyle label = TextStyle(
    fontFamily: familie,
    fontWeight: mittel,
    fontSize: 14,
    height: 1.4,
  );

  /// Knöpfe und Reiter: Label in 15 wie im Web.
  static const TextStyle knopf = TextStyle(
    fontFamily: familie,
    fontWeight: mittel,
    fontSize: 15,
    height: 1.4,
  );

  /// Nebentext.
  static const TextStyle small = TextStyle(
    fontFamily: familie,
    fontWeight: normal,
    fontSize: 14,
    height: 1.5,
  );

  /// Marken („2× Stillen“).
  static const TextStyle marke = TextStyle(
    fontFamily: familie,
    fontWeight: normal,
    fontSize: 13,
    height: 1.4,
  );

  /// Nur Gruppenlabels; die Versalien setzt `MhGruppenLabel`.
  static const TextStyle caption = TextStyle(
    fontFamily: familie,
    fontWeight: mittel,
    fontSize: 12,
    height: 1.4,
    letterSpacing: 0.08 * 12,
  );

  /// Große Werte: dünn (400), Tabellenziffern.
  static const TextStyle number = TextStyle(
    fontFamily: familie,
    fontWeight: normal,
    fontSize: 28,
    height: 1.1,
    letterSpacing: -0.02 * 28,
    fontFeatures: mhTabellenziffern,
  );

  /// Erklärtexte mit Beispielen und Befehlen: Schrift fester Breite.
  static const TextStyle mono = TextStyle(
    // Android kennt „monospace“, iOS nimmt Menlo.
    fontFamily: 'monospace',
    fontFamilyFallback: <String>['Menlo', 'Consolas', 'Courier'],
    fontWeight: normal,
    fontSize: 13,
    height: 1.5,
  );
}
