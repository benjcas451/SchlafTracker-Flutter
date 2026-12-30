import Foundation

/// Grund einer Unterbrechung; Schlüssel und Namen wie in der iPhone-App.
enum Grund: String, CaseIterable, Identifiable {
  case stillen, windel, sonstiges

  var id: String { rawValue }

  /// Feldname in den Antworten der Schnittstelle.
  var spalte: String { "unterbr_\(rawValue)" }

  var anzeige: String {
    switch self {
    case .stillen: "Stillen"
    case .windel: "Windel"
    case .sonstiges: "Sonstiges"
    }
  }
}

/// Zeit aus einer Antwort: ISO 8601 mit Versatz oder `Z`.
private func zeit(_ roh: Any?) -> Date? {
  guard let text = roh as? String else { return nil }
  // ISO8601DateFormatter ist laut Apple für mehrere Threads sicher.
  return isoZeit.date(from: text.trimmingCharacters(in: .whitespaces))
}

private let isoZeit: ISO8601DateFormatter = {
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime]
  return formatter
}()

private func zahl(_ roh: Any?) -> Int? {
  // Wahrheitswerte kommen aus JSON als NSNumber und ließen sich sonst als 0 oder 1 lesen.
  if let nummer = roh as? NSNumber, CFGetTypeID(nummer) != CFBooleanGetTypeID() {
    return nummer.intValue
  }
  return nil
}

/// Ein Schlaf, wie ihn die Schnittstelle ausgibt (Auszug für die Uhr).
struct Schlaf: Equatable {
  let id: Int
  let beginn: Date
  /// `nil`, solange der Schlaf läuft.
  let ende: Date?
  /// Läuft seit über 24 Stunden; vermutlich fehlt das Ende.
  let ueberfaellig: Bool
  let dauerMinuten: Int
  var stillen: Int
  var windel: Int
  var sonstiges: Int

  func zaehler(_ grund: Grund) -> Int {
    switch grund {
    case .stillen: stillen
    case .windel: windel
    case .sonstiges: sonstiges
    }
  }
}

extension Schlaf {
  /// Liest einen Eintrag; `nil`, wenn `id` oder `beginn` fehlen.
  init?(json: [String: Any]?) {
    guard let json, let id = zahl(json["id"]), let beginn = zeit(json["beginn"]) else {
      return nil
    }
    let ende = zeit(json["ende"])
    self.init(
      id: id,
      beginn: beginn,
      ende: ende,
      ueberfaellig: json["ueberfaellig"] as? Bool ?? false,
      dauerMinuten: zahl(json["dauer_minuten"])
        ?? ende.map { Texte.minutenZwischen(beginn, $0) } ?? 0,
      stillen: zahl(json[Grund.stillen.spalte]) ?? 0,
      windel: zahl(json[Grund.windel.spalte]) ?? 0,
      sonstiges: zahl(json[Grund.sonstiges.spalte]) ?? 0)
  }
}

/// Aller Schlaf am heutigen Berliner Kalendertag.
struct Heute: Equatable {
  let minuten: Int
  let tagMinuten: Int
  let schlaefchen: Int

  static let leer = Heute(minuten: 0, tagMinuten: 0, schlaefchen: 0)
}

/// Antwort auf `action=status`: läuft ein Schlaf, seit wann wach, Summe heute.
struct Stand: Equatable {
  /// Der laufende Schlaf oder `nil`.
  let laufender: Schlaf?
  /// Ende des letzten Schlafs; `nil`, wenn einer läuft oder es keinen gibt.
  let wachSeit: Date?
  let heute: Heute
}

extension Stand {
  init(json: [String: Any]) {
    let heute = json["heute"] as? [String: Any]
    self.init(
      laufender: Schlaf(json: json["eintrag"] as? [String: Any]),
      wachSeit: zeit(json["wach_seit"]),
      heute: heute.map {
        Heute(
          minuten: zahl($0["minuten"]) ?? 0,
          tagMinuten: zahl($0["tag_minuten"]) ?? 0,
          schlaefchen: zahl($0["schlaefchen"]) ?? 0)
      } ?? .leer)
  }
}

/// Der letzte Tipp auf „Schläft jetzt“ oder „Aufgewacht“, der sich
/// zurücknehmen lässt.
struct Rueckgaengig: Equatable {
  enum Art: String {
    case start, stop
  }

  let art: Art
  /// Der betroffene Eintrag.
  let id: Int
  /// Nach „Aufgewacht“: das Ende, das dabei entstand.
  var ende: Date? = nil

  /// Text neben dem Knopf „Rückgängig“.
  var hinweis: String { art == .start ? "Schlaf begonnen" : "Schlaf beendet" }

  /// Das iPhone nennt nach „Aufgewacht“ nur den Eintrag. Das Ende steht im
  /// Stand derselben Antwort; mit ihm lässt sich später prüfen, ob der Tipp
  /// noch gilt (`passtZu`).
  func mitEnde(aus stand: Stand?) -> Rueckgaengig {
    guard art == .stop, ende == nil else { return self }
    return Rueckgaengig(art: art, id: id, ende: stand?.wachSeit)
  }

  /// Gibt es den Tipp nach diesem Stand noch? Ein begonnener Schlaf muss
  /// noch laufen, ein beendeter der zuletzt beendete sein. Sonst hat ein
  /// anderes Gerät inzwischen getippt.
  func passtZu(_ stand: Stand?) -> Bool {
    guard let stand else { return false }
    switch art {
    case .start:
      return stand.laufender?.id == id
    case .stop:
      return stand.laufender == nil && ende != nil && stand.wachSeit == ende
    }
  }
}
