import XCTest

@testable import SchlafWatch

/// Erfundene Antworten in der Form, in der Server und iPhone-App sie liefern.
enum Beispiele {
  static let wach = """
    {"laeuft": false, "eintrag": null, "wach_seit": "2026-12-02T14:05:00+01:00",
     "heute": {"minuten": 580, "tag_minuten": 125, "schlaefchen": 2}}
    """

  static let schlaeft = """
    {"laeuft": true,
     "eintrag": {"id": 12, "beginn": "2026-12-02T20:14:00+01:00", "ende": null,
                 "laeuft": true, "ueberfaellig": false, "dauer_minuten": 70, "art": "nacht",
                 "unterbr_stillen": 2, "unterbr_windel": 1, "unterbr_sonstiges": 0,
                 "unterbrechungen": 3, "notiz": null},
     "wach_seit": null,
     "heute": {"minuten": 70, "tag_minuten": 0, "schlaefchen": 0}}
    """

  static let leer = """
    {"laeuft": false, "eintrag": null, "wach_seit": null,
     "heute": {"minuten": 0, "tag_minuten": 0, "schlaefchen": 0}}
    """

  static func eintrag(_ id: Int, beginn: String, ende: String?, dauer: Int) -> String {
    let endeText = ende.map { "\"\($0)\"" } ?? "null"
    return """
      {"id": \(id), "beginn": "\(beginn)", "ende": \(endeText), "dauer_minuten": \(dauer)}
      """
  }

  static func json(_ text: String) -> [String: Any] {
    (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
  }

  static func stand(_ text: String) -> Stand { Stand(json: json(text)) }
}

/// Zeitpunkt aus ISO 8601 (`2026-12-02T13:05:00Z`).
func zeit(_ text: String) -> Date {
  ISO8601DateFormatter().date(from: text)!
}

/// Führt `tun` aus und liefert den geworfenen Fehler dieses Typs; scheitert,
/// wenn nichts oder etwas anderes geworfen wird.
func erwarteFehler<T, F: Error>(
  _ typ: F.Type, file: StaticString = #filePath, line: UInt = #line,
  _ tun: () async throws -> T
) async -> F? {
  do {
    _ = try await tun()
    XCTFail("Es wurde kein Fehler geworfen.", file: file, line: line)
  } catch let fehler as F {
    return fehler
  } catch {
    XCTFail("Unerwarteter Fehler: \(error)", file: file, line: line)
  }
  return nil
}

/// Nachgestelltes iPhone: merkt sich die Anfragen und antwortet mit `antwort`.
final class FakeFunk: HandyFunk {
  var antwort: String
  var erreichbar = true
  private(set) var anfragen: [[String: Any]] = []

  init(_ antwort: String) {
    self.antwort = antwort
  }

  func senden(_ anfrage: Data) async throws -> Data {
    guard erreichbar else { throw NichtErreicht(WatchFunk.nichtErreichbar) }
    anfragen.append((try? JSONSerialization.jsonObject(with: anfrage)) as? [String: Any] ?? [:])
    return Data(antwort.utf8)
  }

  func argumente(_ nummer: Int) -> [String: Any] {
    anfragen[nummer]["arguments"] as? [String: Any] ?? [:]
  }
}

/// Nachgestellter Server: beantwortet die Aufrufe der Reihe nach.
final class FakeHttp: Http {
  private var antworten: [HttpAntwort]
  private(set) var aufrufe: [String] = []
  private(set) var adressen: [String] = []
  private(set) var koerper: [[String: Any]?] = []

  init(_ antworten: HttpAntwort...) {
    self.antworten = antworten
  }

  func senden(methode: String, adresse: String, koerper: Data?) async throws -> HttpAntwort {
    let aktion = adresse.components(separatedBy: "action=").last ?? ""
    aufrufe.append("\(methode) \(aktion)")
    adressen.append(adresse)
    self.koerper.append(
      koerper.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] })
    return antworten.removeFirst()
  }
}

/// Quelle, die mit `antwort` antwortet oder `fehler` wirft und mitzählt.
final class FakeQuelle: SchlafQuelle {
  var antwort: Antwort
  var fehler: Error?
  private(set) var aufrufe: [String] = []

  init(_ antwort: Antwort = Antwort(stand: nil), fehler: Error? = nil) {
    self.antwort = antwort
    self.fehler = fehler
  }

  private func aufruf(_ name: String) throws -> Antwort {
    aufrufe.append(name)
    if let fehler { throw fehler }
    return antwort
  }

  func stand() async throws -> Antwort { try aufruf("stand") }
  func start() async throws -> Antwort { try aufruf("start") }
  func stop() async throws -> Antwort { try aufruf("stop") }

  func unterbrechung(_ grund: Grund, schritt: Int) async throws -> Antwort {
    try aufruf("unterbrechung \(grund.rawValue) \(schritt)")
  }

  func zuruecknehmen(_ tipp: Rueckgaengig) async throws -> Antwort {
    try aufruf("rueckgaengig \(tipp.art.rawValue) \(tipp.id)")
  }
}
