import Foundation

/// Texte für Dauern und Zeiten, im Wortlaut der iPhone-App
/// (`lib/util/dauer_text.dart`, `lib/util/berlin_zeit.dart`).
///
/// Zeiten zeigt die App immer in Berliner Zeit, auch wenn die Uhr in einer
/// anderen Zeitzone steht: So rechnet auch der Server.
enum Texte {

  /// Länger läuft kein Schlaf; danach gilt er als überfällig.
  static let maxMinuten = 24 * 60

  private static let berlin: Calendar = {
    var kalender = Calendar(identifier: .gregorian)
    kalender.timeZone = TimeZone(identifier: "Europe/Berlin") ?? .current
    return kalender
  }()

  private static let wochentage = ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]

  /// `9 Std 40 Min`, `45 Min`, `2 Std`. Negative Werte zählen als 0.
  static func dauer(_ minuten: Int) -> String {
    let m = max(0, minuten)
    if m < 60 { return "\(m) Min" }
    let rest = m % 60
    return "\(m / 60) Std" + (rest == 0 ? "" : " \(rest) Min")
  }

  /// Volle Minuten von `von` bis `bis`, nie negativ.
  static func minutenZwischen(_ von: Date, _ bis: Date) -> Int {
    max(0, Int((bis.timeIntervalSince(von) / 60).rounded(.down)))
  }

  private static func zwei(_ wert: Int) -> String { wert < 10 ? "0\(wert)" : "\(wert)" }

  /// `20:14` in Berliner Zeit.
  static func uhrzeit(_ zeit: Date) -> String {
    let teile = berlin.dateComponents([.hour, .minute], from: zeit)
    return "\(zwei(teile.hour ?? 0)):\(zwei(teile.minute ?? 0))"
  }

  /// Uhrzeit für „Schläft seit …“ und „Wach seit …“: heute nur `20:14`, an
  /// anderen Tagen `Mo., 21.12., 20:14`.
  static func zeitMitTag(_ zeit: Date, jetzt: Date) -> String {
    if berlin.isDate(zeit, inSameDayAs: jetzt) { return uhrzeit(zeit) }
    let teile = berlin.dateComponents([.weekday, .day, .month], from: zeit)
    let tag = wochentage[((teile.weekday ?? 1) - 1) % 7]
    return "\(tag)., \(zwei(teile.day ?? 0)).\(zwei(teile.month ?? 0))., \(uhrzeit(zeit))"
  }
}
