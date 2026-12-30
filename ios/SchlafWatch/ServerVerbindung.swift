import Foundation
import Security

/// Die vom iPhone übernommene Verbindung zum Server. Solange keine hinterlegt
/// ist, läuft alles über das iPhone.
struct ServerVerbindung: Codable, Equatable {
  /// Vollständige Adresse der `api.php`, wie auf dem iPhone eingetragen.
  let adresse: String
  /// Kopfzeile `X-API-Key`; bei mTLS und Cloudflare freiwillig.
  var apiKey: String? = nil
  /// `client.crt` als PEM; nur bei mTLS.
  var zertifikatPem: Data? = nil
  /// `client.key` als PEM; nur bei mTLS.
  var schluesselPem: Data? = nil
  /// Client-ID von Cloudflare Access; nur bei dieser Anmeldung.
  var cfClientId: String? = nil
  /// Client-Secret von Cloudflare Access.
  var cfClientSecret: String? = nil

  var istMtls: Bool { zertifikatPem != nil && schluesselPem != nil }

  var istCloudflare: Bool { cfClientId != nil && cfClientSecret != nil }

  /// Kurzbeschreibung für die Statuszeile der Uhr.
  var beschreibung: String {
    if istCloudflare { return apiKey == nil ? "Direkt · Cloudflare" : "Direkt · Cloudflare + Key" }
    if istMtls { return apiKey == nil ? "Direkt · mTLS" : "Direkt · mTLS + Key" }
    return "Direkt · API-Key"
  }
}

extension ServerVerbindung {
  /// Baut die Verbindung aus der Antwort des iPhones auf `verbindung`.
  /// Liefert `nil`, wenn es nichts zu übernehmen gibt (Betriebsart „Lokal“)
  /// oder die Uhr die Anmeldung nicht kennt.
  init?(antwort: [String: Any]) {
    func text(_ feld: String) -> String? {
      let wert = (antwort[feld] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      return wert?.isEmpty == false ? wert : nil
    }
    guard let adresse = text("base_url"), adresse.hasPrefix("https://") else { return nil }
    let key = text("api_key")

    switch antwort["mode"] as? String {
    case "apiKey":
      guard let key else { return nil }
      self.init(adresse: adresse, apiKey: key)

    case "api":
      guard
        let zertifikat = text("client_cert").flatMap({ Data(base64Encoded: $0) }),
        let schluessel = text("client_key").flatMap({ Data(base64Encoded: $0) })
      else { return nil }
      self.init(
        adresse: adresse, apiKey: key, zertifikatPem: zertifikat, schluesselPem: schluessel)

    case "cloudflare":
      // Ein halbes Token ist so gut wie keines.
      guard let id = text("cf_access_client_id"), let secret = text("cf_access_client_secret")
      else { return nil }
      self.init(adresse: adresse, apiKey: key, cfClientId: id, cfClientSecret: secret)

    default:
      return nil
    }
  }
}

/// Legt die übernommene Verbindung im Schlüsselbund der Uhr ab.
enum VerbindungSpeicher {

  private static let dienst = "org.dwarftsch.schlaf.watch"
  private static let konto = "server-verbindung"

  private static var suche: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: dienst,
      kSecAttrAccount as String: konto,
    ]
  }

  static func laden() -> ServerVerbindung? {
    var abfrage = suche
    abfrage[kSecReturnData as String] = true
    abfrage[kSecMatchLimit as String] = kSecMatchLimitOne
    var ergebnis: CFTypeRef?
    guard
      SecItemCopyMatching(abfrage as CFDictionary, &ergebnis) == errSecSuccess,
      let daten = ergebnis as? Data
    else { return nil }
    return try? JSONDecoder().decode(ServerVerbindung.self, from: daten)
  }

  static func speichern(_ verbindung: ServerVerbindung) {
    guard let daten = try? JSONEncoder().encode(verbindung) else { return }
    loeschen()
    var eintrag = suche
    eintrag[kSecValueData as String] = daten
    eintrag[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    SecItemAdd(eintrag as CFDictionary, nil)
  }

  static func loeschen() {
    SecItemDelete(suche as CFDictionary)
  }
}
