import Foundation

/// Erfundene Daten für Bildschirmfotos und Tests, ohne iPhone und ohne
/// Server. Nur im Debug-Build; Start im Simulator mit
///
///     xcrun simctl launch <gerät> org.dwarftsch.schlaf.watchkitapp -MhBildschirmfoto schlaeft
///
/// Werte: wach, schlaeft, rueckgaengig, ueberfaellig, fehler, verbindung.
enum Bildschirmfoto {

  #if DEBUG
    private static var lage: String? {
      UserDefaults.standard.string(forKey: "MhBildschirmfoto")
    }

    static var quelle: SchlafQuelle? { lage.map { BeispielQuelle(lage: $0) } }

    static var ansicht: StartAnsicht { lage == "verbindung" ? .verbindung : .stand }
  #else
    // Im Release-Build fragt die Uhr immer das iPhone oder den Server.
    static var quelle: SchlafQuelle? { nil }

    static var ansicht: StartAnsicht { .stand }
  #endif
}

#if DEBUG
  /// Quelle mit erfundenen Daten; verhält sich wie die iPhone-App.
  final class BeispielQuelle: SchlafQuelle {
    private let lage: String
    private let jetzt: () -> Date
    private var laufender: Schlaf?
    private var wachSeit: Date?
    private var tipp: Rueckgaengig?
    private var naechsteId = 41

    init(lage: String, jetzt: @escaping () -> Date = Date.init) {
      self.lage = lage
      self.jetzt = jetzt
      let nun = jetzt()
      switch lage {
      case "schlaeft", "rueckgaengig":
        let schlaf = self.schlaf(beginn: nun.addingTimeInterval(-70 * 60), stillen: 2, windel: 1)
        laufender = schlaf
        if lage == "rueckgaengig" { tipp = Rueckgaengig(art: .start, id: schlaf.id) }
      case "ueberfaellig":
        laufender = schlaf(beginn: nun.addingTimeInterval(-26 * 3600), ueberfaellig: true)
      default:
        wachSeit = nun.addingTimeInterval(-125 * 60)
      }
    }

    private func schlaf(
      beginn: Date, stillen: Int = 0, windel: Int = 0, ueberfaellig: Bool = false
    ) -> Schlaf {
      naechsteId += 1
      return Schlaf(
        id: naechsteId,
        beginn: beginn,
        ende: nil,
        ueberfaellig: ueberfaellig,
        dauerMinuten: min(Texte.maxMinuten, Texte.minutenZwischen(beginn, jetzt())),
        stillen: stillen,
        windel: windel,
        sonstiges: 0)
    }

    private func antwort(_ meldung: String? = nil) -> Antwort {
      Antwort(
        stand: Stand(
          laufender: laufender, wachSeit: wachSeit,
          heute: Heute(minuten: 580, tagMinuten: 125, schlaefchen: 2)),
        rueckgaengig: tipp,
        meldung: meldung)
    }

    func stand() async throws -> Antwort {
      if lage == "fehler" { throw QuelleFehler(WatchFunk.nichtErreichbar) }
      return antwort()
    }

    func start() async throws -> Antwort {
      let neu = schlaf(beginn: jetzt())
      laufender = neu
      wachSeit = nil
      tipp = Rueckgaengig(art: .start, id: neu.id)
      return antwort()
    }

    func stop() async throws -> Antwort {
      guard let alt = laufender else {
        throw QuelleFehler("Es läuft kein Schlaf.", antwort: antwort())
      }
      let nun = jetzt()
      laufender = nil
      wachSeit = nun
      tipp = Rueckgaengig(art: .stop, id: alt.id, ende: nun)
      return antwort("Aufgewacht nach \(Texte.dauer(Texte.minutenZwischen(alt.beginn, nun)))")
    }

    func unterbrechung(_ grund: Grund, schritt: Int) async throws -> Antwort {
      guard var schlaf = laufender else {
        throw QuelleFehler("Es läuft kein Schlaf.", antwort: antwort())
      }
      func neu(_ wert: Int) -> Int { min(20, max(0, wert + schritt)) }
      switch grund {
      case .stillen: schlaf.stillen = neu(schlaf.stillen)
      case .windel: schlaf.windel = neu(schlaf.windel)
      case .sonstiges: schlaf.sonstiges = neu(schlaf.sonstiges)
      }
      laufender = schlaf
      return antwort()
    }

    func zuruecknehmen(_ tipp: Rueckgaengig) async throws -> Antwort {
      self.tipp = nil
      switch tipp.art {
      case .start:
        laufender = nil
        wachSeit = jetzt().addingTimeInterval(-125 * 60)
        return antwort("Zurückgenommen")
      case .stop:
        laufender = schlaf(beginn: jetzt().addingTimeInterval(-70 * 60))
        wachSeit = nil
        return antwort("Schläft weiter")
      }
    }
  }
#endif
