import Foundation

/// Was eine Quelle nach jedem Aufruf liefert: den Stand und alles, was die
/// Oberfläche dazu zeigt.
struct Antwort: Equatable {
  /// `nil`, solange nichts bekannt ist.
  var stand: Stand?
  /// Der Tipp, der sich zurücknehmen lässt, oder `nil`.
  var rueckgaengig: Rueckgaengig? = nil
  /// Tipps, die auf dem iPhone auf die Verbindung zum Server warten.
  var wartend = 0
  /// Kurzer Hinweis, zum Beispiel „Aufgewacht nach 45 Min“.
  var meldung: String? = nil
}

/// Woher die Uhr den Stand hat und wohin sie tippt: über das iPhone
/// (`HandyQuelle`) oder direkt beim Server (`DirektQuelle`).
///
/// Fehler kommen als `QuelleFehler` oder `NichtErreicht`.
protocol SchlafQuelle {
  /// Lädt den Stand.
  func stand() async throws -> Antwort

  /// „Schläft jetzt“.
  func start() async throws -> Antwort

  /// „Aufgewacht“.
  func stop() async throws -> Antwort

  /// Zähler am laufenden Schlaf: `schritt` 1 oder -1.
  func unterbrechung(_ grund: Grund, schritt: Int) async throws -> Antwort

  /// „Rückgängig“ für genau diesen Tipp.
  func zuruecknehmen(_ tipp: Rueckgaengig) async throws -> Antwort
}

/// Die Anfrage ist fehlgeschlagen. `text` ist für die Anzeige gedacht;
/// `antwort` der Stand, den die Quelle trotzdem kennt.
struct QuelleFehler: Error, Equatable {
  let text: String
  var antwort: Antwort? = nil

  init(_ text: String, antwort: Antwort? = nil) {
    self.text = text
    self.antwort = antwort
  }
}

/// Die Anfrage hat ihr Ziel nachweislich nicht erreicht: Es wurde nichts
/// geschrieben. Nur dann darf die Uhr gefahrlos den anderen Weg nehmen; bei
/// jedem anderen Fehler könnte der Tipp schon angekommen sein.
struct NichtErreicht: Error, Equatable {
  let text: String

  init(_ text: String) {
    self.text = text
  }
}
