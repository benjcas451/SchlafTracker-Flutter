import Foundation

/// Zustand der Uhr-Oberfläche.
///
/// Die Uhr speichert keine Einträge. Sie fragt über das iPhone
/// (`HandyQuelle`) oder, sobald sie dessen Verbindung übernommen hat, direkt
/// beim Server (`DirektQuelle`); den Weg wählt `Wegewahl`. Tipps laufen
/// nacheinander, damit schnelle Tipps sich nicht überholen.
///
/// `beispiel`: nur für Bildschirmfotos und Tests, eine Quelle mit erfundenen
/// Daten statt iPhone und Server.
@MainActor
final class UhrModell: ObservableObject {

  static let ueberHandy = "Über iPhone"

  static let nichtsZuUebernehmen =
    "Auf dem iPhone ist kein Server eingerichtet. Dort liegen die Einträge auf dem "
    + "Gerät, und die Uhr fragt weiter über das iPhone."

  @Published private(set) var anzeige = Anzeige()

  /// Der Stand wird gerade neu geladen.
  @Published private(set) var laedt = false

  @Published private var offen = 0

  /// Die übernommene Verbindung; `nil`: Alles läuft über das iPhone.
  @Published private(set) var verbindung: ServerVerbindung?

  /// Fehler beim Übernehmen der Verbindung, für die Ansicht „Verbindung“.
  @Published private(set) var verbindungFehler: String?

  private let beispiel: SchlafQuelle?
  /// WatchConnectivity; entsteht erst, wenn die Uhr wirklich das iPhone fragt.
  private lazy var funk: HandyFunk = WatchFunk()
  private var direkt: DirektQuelle?
  private var kette: Task<Void, Never>?

  /// Es läuft eine Anfrage; die Hauptaktion solange sperren.
  var beschaeftigt: Bool { offen > 0 }

  /// Statuszeile: „Über iPhone“ oder zum Beispiel „Direkt · API-Key“.
  var statusText: String { verbindung?.beschreibung ?? Self.ueberHandy }

  init(beispiel: SchlafQuelle? = nil) {
    self.beispiel = beispiel
    guard beispiel == nil, let gespeichert = VerbindungSpeicher.laden() else { return }
    do {
      direkt = try DirektQuelle(verbindung: gespeichert)
      verbindung = gespeichert
    } catch {
      // Das abgelegte Zertifikat ist unbrauchbar geworden: zurück zum iPhone.
      VerbindungSpeicher.loeschen()
    }
  }

  /// Fertig, sobald alle begonnenen Anfragen durch sind (für Tests).
  func bereit() async {
    while let lauf = kette {
      await lauf.value
      if lauf == kette { break }
    }
  }

  // MARK: - Aktionen

  /// Beim Öffnen, beim Zurückkehren und auf „Aktualisieren“.
  func aktualisieren() {
    ausfuehren(laden: true) { try await $0.stand() }
  }

  func schlaeftJetzt() {
    ausfuehren { try await $0.start() }
  }

  func aufgewacht() {
    ausfuehren { try await $0.stop() }
  }

  /// Zähler am laufenden Schlaf; jeder Tipp speichert sofort.
  func zaehlen(_ grund: Grund, schritt: Int) {
    ausfuehren { try await $0.unterbrechung(grund, schritt: schritt) }
  }

  func rueckgaengigMachen() {
    guard let tipp = anzeige.rueckgaengig else { return }
    ausfuehren { try await $0.zuruecknehmen(tipp) }
  }

  private var wege: Wegewahl {
    if let beispiel { return Wegewahl(direkt: nil, handy: beispiel) }
    return Wegewahl(
      direkt: direkt, handy: HandyQuelle(funk: funk, server: verbindung?.adresse))
  }

  private func ausfuehren(
    laden: Bool = false,
    _ aktion: @escaping (SchlafQuelle) async throws -> Antwort
  ) {
    let wege = self.wege
    offen += 1
    if laden { laedt = true }
    nacheinander { [weak self] in
      let ergebnis: Result<Wegewahl.Ergebnis, Error>
      do {
        ergebnis = .success(try await wege.ausfuehren(aktion))
      } catch {
        ergebnis = .failure(error)
      }
      guard let self else { return }
      self.offen -= 1
      if laden { self.laedt = false }
      switch ergebnis {
      case .success(let antwort):
        self.anzeige = Ablauf.nachAntwort(self.anzeige, antwort)
      case .failure(let fehler):
        self.anzeige = Ablauf.nachFehler(self.anzeige, fehler)
      }
    }
  }

  private func nacheinander(_ tun: @escaping @MainActor () async -> Void) {
    let vorher = kette
    kette = Task { @MainActor in
      await vorher?.value
      await tun()
    }
  }

  // MARK: - Verbindung übernehmen

  /// Holt die auf dem iPhone eingerichtete Verbindung zum Server und legt
  /// sie auf der Uhr ab. Danach gehen Anfragen direkt an den Server.
  func verbindungUebernehmen() {
    guard beispiel == nil else { return }
    let funk = self.funk
    offen += 1
    verbindungFehler = nil
    nacheinander { [weak self] in
      let ergebnis: Result<(ServerVerbindung, DirektQuelle), Error>
      do {
        let antwort = try await HandyQuelle(funk: funk).verbindung()
        guard let neu = ServerVerbindung(antwort: antwort) else {
          throw QuelleFehler(Self.nichtsZuUebernehmen)
        }
        ergebnis = .success((neu, try DirektQuelle(verbindung: neu)))
      } catch {
        ergebnis = .failure(error)
      }
      guard let self else { return }
      self.offen -= 1
      switch ergebnis {
      case .success(let (neu, quelle)):
        VerbindungSpeicher.speichern(neu)
        self.verbindung = neu
        self.direkt = quelle
        self.aktualisieren()
      case .failure(let fehler):
        self.verbindungFehler =
          (fehler as? QuelleFehler)?.text ?? (fehler as? NichtErreicht)?.text
          ?? (fehler as? ZertifikatFehler)?.text
          ?? "Die Verbindung ließ sich nicht übernehmen."
      }
    }
  }

  /// Verwirft die übernommene Verbindung; alles läuft wieder über das iPhone.
  func verbindungEntfernen() {
    VerbindungSpeicher.loeschen()
    verbindung = nil
    direkt = nil
    verbindungFehler = nil
    aktualisieren()
  }
}
