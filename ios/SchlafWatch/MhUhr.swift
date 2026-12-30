import SwiftUI

// ============================================================================
// Minze & Honig – Farben und Schrift der Uhr (watchOS)
// Quelle: DesignGuide/tokens/design-tokens.json (semantic.dark, typography).
// Guide, Abschnitt 12 „Uhren“: nur die Dunkel-Rollen, Figtree, Flächen
// neutral statt Pastell, die Datenfarbe höchstens als Punkt oder
// Symbolfarbe. Der schwarze Grund von watchOS bleibt. Kein UIKit.
// Bausteine benutzen nur diese Rollen, nie Skalenwerte.
// ============================================================================

private func mhFarbe(_ wert: UInt32) -> Color {
  Color(
    red: Double((wert >> 16) & 0xFF) / 255,
    green: Double((wert >> 8) & 0xFF) / 255,
    blue: Double(wert & 0xFF) / 255)
}

/// Die Dunkel-Rollen des Guides (Auszug, den die Uhr braucht). Namen wie in
/// design-tokens.json. Die Uhr ist immer dunkel.
enum MhUhr {
  static let surface = mhFarbe(0x262A28)
  static let surfaceSubtle = mhFarbe(0x2B302D)
  static let border = mhFarbe(0x343A36)
  static let text = mhFarbe(0xE6EAE7)
  static let textStrong = mhFarbe(0xFFFFFF)
  static let textSecondary = mhFarbe(0xA9B0AB)
  static let textTertiary = mhFarbe(0x8A938D)
  static let textDisabled = mhFarbe(0x6B736E)
  static let primary = mhFarbe(0x82BD9B)
  static let onPrimary = mhFarbe(0x1F2221)
  static let danger = mhFarbe(0xF0B6B1)
  static let textGreen = mhFarbe(0xA8D5BA)
  static let warningFg = mhFarbe(0xF7E8A4)
  /// Datenfarben, nur für das kleine Symbol über dem Zustand.
  static let data1 = mhFarbe(0xA8D5BA)
  static let data2 = mhFarbe(0xF7E8A4)

  /// Karten und Zeilen mit eigener Fläche.
  static let radiusLg: CGFloat = 14
  /// Haarlinie.
  static let linie: CGFloat = 1
  /// Kleinste Tippfläche (Guide: 44 pt auf iOS und watchOS).
  static let tippflaeche: CGFloat = 44
}

/// Schriftstile der Uhr in Figtree (400, 500, 600; keine Kursive), über
/// `UIAppFonts` der Info.plist eingebunden. Die Größen folgen watchOS und
/// wachsen mit der eingestellten Textgröße; Gewichte wie im Guide: Titel 600,
/// Text 400, Bedienung 500, große Zahlen dünn.
extension Font {
  /// Große Werte („1 Std 10 Min“): dünn, in Textfarbe, mit Tabellenziffern.
  static let mhZahl = Font.custom("Figtree-Regular", size: 28, relativeTo: .title2)
    .monospacedDigit()
  /// Zählerstand in einer Zeile.
  static let mhWert = Font.custom("Figtree-SemiBold", size: 19, relativeTo: .headline)
    .monospacedDigit()
  /// Titel einer Ansicht.
  static let mhTitel = Font.custom("Figtree-SemiBold", size: 17, relativeTo: .headline)
  /// Knöpfe und Namen von Zeilen.
  static let mhLabel = Font.custom("Figtree-Medium", size: 16, relativeTo: .body)
  /// Nebentext, Hinweise, Fehlertexte.
  static let mhKlein = Font.custom("Figtree-Regular", size: 14, relativeTo: .footnote)
    .monospacedDigit()
  /// Gruppenlabel in Versalien („UNTERBRECHUNGEN“).
  static let mhGruppe = Font.custom("Figtree-Medium", size: 11, relativeTo: .caption2)
}
