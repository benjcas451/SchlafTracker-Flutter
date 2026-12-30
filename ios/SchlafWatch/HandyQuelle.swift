import Foundation

/// Transport zur iPhone-App: schickt die Anfrage und liefert die rohe
/// Antwort. Wirft `NichtErreicht`, wenn das iPhone nicht erreichbar ist.
protocol HandyFunk {
  func senden(_ anfrage: Data) async throws -> Data
}

/// Der Weg über das iPhone: Die iPhone-App führt die Anfrage auf der dort
/// eingestellten Betriebsart aus (Datenbank auf dem Gerät oder Server) und
/// antwortet mit dem Stand. Gegenstück: `lib/uhr/uhr_bruecke.dart`.
///
/// Protokoll (JSON, UTF-8):
///
///     Anfrage: {"action": "…", "arguments": {…}}
///     Antwort: {"ok": true, "data": {…}} oder {"ok": false, "error": "…", "data": {…}}
///
/// `server`: Hat die Uhr eine Verbindung übernommen und weicht nur aus, nennt
/// sie dem iPhone deren Adresse. Nutzt das iPhone inzwischen eine andere
/// Datenquelle, lehnt es ab, statt den Tipp woanders einzutragen.
struct HandyQuelle: SchlafQuelle {
  let funk: HandyFunk
  var server: String? = nil

  func stand() async throws -> Antwort {
    try antwort(await frage("status"))
  }

  func start() async throws -> Antwort {
    try antwort(await frage("start"))
  }

  func stop() async throws -> Antwort {
    try antwort(await frage("stop"))
  }

  func unterbrechung(_ grund: Grund, schritt: Int) async throws -> Antwort {
    try antwort(await frage("unterbrechung", ["grund": grund.rawValue, "schritt": schritt]))
  }

  func zuruecknehmen(_ tipp: Rueckgaengig) async throws -> Antwort {
    try antwort(await frage("rueckgaengig", ["art": tipp.art.rawValue, "id": tipp.id]))
  }

  /// Die auf dem iPhone eingerichtete Verbindung zum Server, zum Übernehmen
  /// auf die Uhr (siehe `ServerVerbindung.init(antwort:)`).
  func verbindung() async throws -> [String: Any] {
    try daten(await frage("verbindung"))
  }

  // MARK: - Protokoll

  private func frage(_ aktion: String, _ argumente: [String: Any]? = nil) async throws
    -> [String: Any]
  {
    var anfrage: [String: Any] = ["action": aktion]
    var mitServer = argumente
    if let server {
      mitServer = (mitServer ?? [:]).merging(["server": server]) { alt, _ in alt }
    }
    if let mitServer { anfrage["arguments"] = mitServer }

    let roh = try await funk.senden(JSONSerialization.data(withJSONObject: anfrage))
    guard let antwort = try? JSONSerialization.jsonObject(with: roh) as? [String: Any] else {
      throw QuelleFehler("Die Antwort der iPhone-App ist nicht lesbar.")
    }
    return antwort
  }

  /// Die Daten einer gelungenen Antwort; sonst `QuelleFehler` mit dem Text
  /// des iPhones.
  private func daten(_ antwort: [String: Any]) throws -> [String: Any] {
    let daten = antwort["data"] as? [String: Any]
    if antwort["ok"] as? Bool == true { return daten ?? [:] }
    let text = (antwort["error"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    throw QuelleFehler(
      text ?? "Die iPhone-App meldet einen Fehler.", antwort: daten.map(lesen))
  }

  private func antwort(_ antwort: [String: Any]) throws -> Antwort {
    lesen(try daten(antwort))
  }

  private func lesen(_ daten: [String: Any]) -> Antwort {
    var tipp: Rueckgaengig?
    // Das iPhone führt selbst Buch, was sich zurücknehmen lässt.
    if let roh = daten["rueckgaengig"] as? [String: Any],
      let art = (roh["art"] as? String).flatMap(Rueckgaengig.Art.init(rawValue:)),
      let id = roh["id"] as? Int
    {
      tipp = Rueckgaengig(art: art, id: id)
    }
    return Antwort(
      stand: (daten["status"] as? [String: Any]).map(Stand.init(json:)),
      rueckgaengig: tipp,
      wartend: daten["wartend"] as? Int ?? 0,
      meldung: (daten["meldung"] as? String).flatMap { $0.isEmpty ? nil : $0 })
  }
}
