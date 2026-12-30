import Foundation
// SecIdentity ist ein für mehrere Threads sicherer CF-Typ, im SDK aber (noch)
// nicht als Sendable gekennzeichnet.
@preconcurrency import Security

/// Was vom Server zurückkam.
struct HttpAntwort {
  let status: Int
  let text: String
  /// Ziel einer Weiterleitung (Kopfzeile `Location`) oder leer.
  var ziel = ""
  /// Die Antwort trägt die Kopfzeile `cf-ray`: Sie kam über Cloudflare.
  var ueberCloudflare = false
}

/// Eine Anfrage an die Schnittstelle. Wirft `NichtErreicht`, wenn schon der
/// Verbindungsaufbau scheitert, und `QuelleFehler`, wenn die Verbindung
/// danach abreißt (dann ist offen, ob die Anfrage ankam).
protocol Http {
  func senden(methode: String, adresse: String, koerper: Data?) async throws -> HttpAntwort
}

/// Der direkte Weg: Die Uhr spricht die `api.php` selbst an, mit der Adresse
/// und der Anmeldung, die sie vom iPhone übernommen hat. Aufrufe und Regeln
/// wie in der iPhone-App (`lib/services/api_service.dart`,
/// `lib/state/app_state.dart`).
struct DirektQuelle: SchlafQuelle {
  let adresse: String
  let http: Http

  /// 409: läuft schon einer, läuft keiner, nicht mehr der neueste.
  private struct Konflikt: Error {
    let text: String
  }

  func stand() async throws -> Antwort {
    Antwort(stand: try await status())
  }

  func start() async throws -> Antwort {
    try await tippen {
      let schlaf = try await schreiben("start", nil)
      return Antwort(
        stand: try await status(), rueckgaengig: Rueckgaengig(art: .start, id: schlaf.id))
    }
  }

  func stop() async throws -> Antwort {
    try await tippen {
      let schlaf = try await schreiben("stop", nil)
      return Antwort(
        stand: try await status(),
        rueckgaengig: Rueckgaengig(art: .stop, id: schlaf.id, ende: schlaf.ende),
        meldung: "Aufgewacht nach \(Texte.dauer(schlaf.dauerMinuten))")
    }
  }

  func unterbrechung(_ grund: Grund, schritt: Int) async throws -> Antwort {
    try await tippen {
      _ = try await schreiben("unterbrechung", ["grund": grund.rawValue, "schritt": schritt])
      return Antwort(stand: try await status())
    }
  }

  func zuruecknehmen(_ tipp: Rueckgaengig) async throws -> Antwort {
    try await tippen {
      switch tipp.art {
      case .start:
        // Nach „Schläft jetzt“: der eben begonnene Eintrag verschwindet.
        _ = try await anfrage("POST", "delete", ["id": tipp.id])
        return Antwort(stand: try await status(), meldung: "Zurückgenommen")
      case .stop:
        // Nach „Aufgewacht“: `ende: null` öffnet den Eintrag wieder.
        _ = try await schreiben("update", ["id": tipp.id, "ende": NSNull()])
        return Antwort(stand: try await status(), meldung: "Schläft weiter")
      }
    }
  }

  // MARK: - Aufrufe

  /// Ein 409 heißt meist, dass ein anderes Gerät schon getippt hat: Dann
  /// kommt der neu geladene Stand mit einem Hinweis statt eines Fehlers.
  private func tippen(_ tun: () async throws -> Antwort) async throws -> Antwort {
    do {
      return try await tun()
    } catch let konflikt as Konflikt {
      return Antwort(
        stand: try await status(), meldung: "\(konflikt.text) Der Stand wurde neu geladen.")
    }
  }

  private func status() async throws -> Stand {
    Stand(json: try await anfrage("GET", "status", nil))
  }

  private func schreiben(_ aktion: String, _ koerper: [String: Any]?) async throws -> Schlaf {
    let antwort = try await anfrage("POST", aktion, koerper)
    guard let schlaf = Schlaf(json: antwort["eintrag"] as? [String: Any]) else {
      throw QuelleFehler("Die Antwort des Servers ist nicht lesbar.")
    }
    return schlaf
  }

  private func anfrage(_ methode: String, _ aktion: String, _ koerper: [String: Any]?)
    async throws -> [String: Any]
  {
    let trenner = adresse.contains("?") ? "&" : "?"
    let antwort = try await http.senden(
      methode: methode,
      adresse: "\(adresse)\(trenner)action=\(aktion)",
      koerper: try koerper.map { try JSONSerialization.data(withJSONObject: $0) })
    return try auswerten(antwort)
  }

  private func auswerten(_ antwort: HttpAntwort) throws -> [String: Any] {
    let status = antwort.status
    // Cloudflare Access fängt die Anfrage am Rand ab; der Server hat sie
    // dann nie gesehen und der Weg über das iPhone ist gefahrlos.
    if (300..<400).contains(status) {
      if antwort.ziel.contains("cloudflareaccess.com") {
        throw NichtErreicht("Cloudflare Access hat die Uhr abgewiesen.")
      }
      throw QuelleFehler("Der Server leitet weiter (\(status)).")
    }
    let json =
      (try? JSONSerialization.jsonObject(with: Data(antwort.text.utf8))) as? [String: Any]
    let vomServer = (json?["error"] as? String)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .flatMap { $0.isEmpty ? nil : $0 }
    if status == 403, antwort.ueberCloudflare, vomServer == nil {
      throw NichtErreicht("Cloudflare Access hat den Zugriff abgelehnt.")
    }
    if status == 401 || status == 403 {
      throw QuelleFehler(
        "Die Anmeldung wurde abgelehnt (\(status)). Bitte die Verbindung am iPhone "
          + "prüfen und auf der Uhr neu übernehmen.")
    }
    if status == 409 { throw Konflikt(text: vomServer ?? "Der Stand hat sich geändert.") }
    if status >= 400 {
      throw QuelleFehler(vomServer ?? "Der Server meldet einen Fehler (\(status)).")
    }
    guard let json else { throw QuelleFehler("Die Antwort des Servers war kein JSON.") }
    return json
  }
}

extension DirektQuelle {
  /// Wirft `ZertifikatFehler`, wenn das Client-Zertifikat unbrauchbar ist.
  init(verbindung: ServerVerbindung) throws {
    self.init(adresse: verbindung.adresse, http: try UrlHttp(verbindung: verbindung))
  }
}

/// `Http` über `URLSession`, mit der Anmeldung der Verbindung.
final class UrlHttp: NSObject, Http, URLSessionTaskDelegate {

  private let verbindung: ServerVerbindung
  private let identitaet: SecIdentity?
  private let konfiguration: URLSessionConfiguration

  /// Baut bei mTLS gleich die Identität: Ein unbrauchbares Zertifikat soll
  /// beim Übernehmen auffallen, nicht erst beim nächsten Tipp.
  init(verbindung: ServerVerbindung) throws {
    self.verbindung = verbindung
    if let zertifikat = verbindung.zertifikatPem, let schluessel = verbindung.schluesselPem {
      identitaet = try ClientIdentitaet.make(certPEM: zertifikat, keyPEM: schluessel)
    } else {
      identitaet = nil
    }
    konfiguration = .ephemeral
    konfiguration.timeoutIntervalForRequest = 15
    konfiguration.waitsForConnectivity = false
    super.init()
  }

  func senden(methode: String, adresse: String, koerper: Data?) async throws -> HttpAntwort {
    guard let url = URL(string: adresse) else {
      throw NichtErreicht("Die Adresse des Servers ist ungültig.")
    }
    var anfrage = URLRequest(url: url)
    anfrage.httpMethod = methode
    anfrage.setValue("application/json", forHTTPHeaderField: "Accept")
    if let apiKey = verbindung.apiKey {
      anfrage.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
    }
    if let id = verbindung.cfClientId, let secret = verbindung.cfClientSecret {
      anfrage.setValue(id, forHTTPHeaderField: "CF-Access-Client-Id")
      anfrage.setValue(secret, forHTTPHeaderField: "CF-Access-Client-Secret")
    }
    if let koerper {
      anfrage.setValue("application/json", forHTTPHeaderField: "Content-Type")
      anfrage.httpBody = koerper
    }

    let session = URLSession(configuration: konfiguration, delegate: self, delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    let daten: Data
    let antwort: URLResponse
    do {
      (daten, antwort) = try await session.data(for: anfrage)
    } catch {
      throw Self.einordnen(error, methode: methode)
    }
    guard let http = antwort as? HTTPURLResponse else {
      throw QuelleFehler("Die Antwort des Servers ist nicht lesbar.")
    }
    return HttpAntwort(
      status: http.statusCode,
      text: String(data: daten, encoding: .utf8) ?? "",
      ziel: http.value(forHTTPHeaderField: "Location") ?? "",
      ueberCloudflare: http.value(forHTTPHeaderField: "cf-ray") != nil)
  }

  /// Nur Fehler, bei denen die Verbindung nachweislich nie zustande kam,
  /// gelten als „nie gesendet“. Alles Mehrdeutige (Zeitüberschreitung,
  /// Abbruch mitten in der Übertragung) wird gemeldet, statt es zu wiederholen.
  private static func einordnen(_ fehler: Error, methode: String) -> Error {
    if let fehler = fehler as? URLError {
      switch fehler.code {
      case .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
        .internationalRoamingOff, .dataNotAllowed, .secureConnectionFailed,
        .serverCertificateUntrusted, .serverCertificateHasBadDate,
        .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
        .clientCertificateRejected, .clientCertificateRequired:
        return NichtErreicht("Der Server ist von der Uhr aus nicht erreichbar.")
      default:
        break
      }
    }
    let unklar = methode == "GET" ? "" : " Ob der Tipp angekommen ist, ist unklar."
    return QuelleFehler("Die Verbindung zum Server wurde unterbrochen.\(unklar)")
  }

  // MARK: - URLSessionTaskDelegate

  /// Weiterleitungen selbst auswerten: Sonst landet die Anmeldeseite von
  /// Cloudflare Access als HTML im JSON-Leser.
  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    guard
      challenge.protectionSpace.authenticationMethod
        == NSURLAuthenticationMethodClientCertificate,
      let identitaet
    else {
      // Das Zertifikat des Servers weiter gegen die Vertrauensanker des Systems prüfen.
      completionHandler(.performDefaultHandling, nil)
      return
    }
    completionHandler(
      .useCredential,
      URLCredential(identity: identitaet, certificates: nil, persistence: .forSession))
  }
}
