import XCTest

@testable import SchlafWatch

final class ServerVerbindungTests: XCTestCase {

  private let adresse = "https://example.org/schlaf-tracker/api.php"

  func testBetriebsartLokalNichtsZuUebernehmen() {
    XCTAssertNil(ServerVerbindung(antwort: ["mode": "lokal"]))
  }

  func testApiKey() throws {
    let verbindung = try XCTUnwrap(
      ServerVerbindung(antwort: ["mode": "apiKey", "base_url": adresse, "api_key": "erfunden"]))
    XCTAssertEqual(verbindung.adresse, adresse)
    XCTAssertEqual(verbindung.apiKey, "erfunden")
    XCTAssertEqual(verbindung.beschreibung, "Direkt · API-Key")
    // Ohne Schlüssel gibt es bei dieser Anmeldung keine Verbindung.
    XCTAssertNil(
      ServerVerbindung(antwort: ["mode": "apiKey", "base_url": adresse, "api_key": ""]))
  }

  func testMtlsMitZertifikatUndSchluesselAlsBase64DerKeyIstFreiwillig() throws {
    let pem = Data("-----BEGIN CERTIFICATE-----\nZXJmdW5kZW4=\n-----END CERTIFICATE-----\n".utf8)
    let base64 = pem.base64EncodedString()
    var verbindung = try XCTUnwrap(
      ServerVerbindung(antwort: [
        "mode": "api", "base_url": adresse, "api_key": "",
        "client_cert": base64, "client_key": base64,
      ]))
    XCTAssertTrue(verbindung.istMtls)
    XCTAssertNil(verbindung.apiKey)
    XCTAssertEqual(verbindung.zertifikatPem, pem)
    XCTAssertEqual(verbindung.beschreibung, "Direkt · mTLS")
    verbindung.apiKey = "erfunden"
    XCTAssertEqual(verbindung.beschreibung, "Direkt · mTLS + Key")
    // Fehlt eine der beiden Dateien, bleibt es beim Weg über das iPhone.
    XCTAssertNil(
      ServerVerbindung(antwort: ["mode": "api", "base_url": adresse, "client_cert": base64]))
  }

  func testCloudflareAccessBrauchtBeideKopfzeilen() throws {
    let verbindung = try XCTUnwrap(
      ServerVerbindung(antwort: [
        "mode": "cloudflare", "base_url": adresse, "api_key": "erfunden",
        "cf_access_client_id": "erfunden.access", "cf_access_client_secret": "geheim",
      ]))
    XCTAssertTrue(verbindung.istCloudflare)
    XCTAssertEqual(verbindung.beschreibung, "Direkt · Cloudflare + Key")
    XCTAssertNil(
      ServerVerbindung(antwort: [
        "mode": "cloudflare", "base_url": adresse, "cf_access_client_id": "nur-id",
      ]))
  }

  func testNurHttpsUndNurBekannteAnmeldungen() {
    XCTAssertNil(
      ServerVerbindung(antwort: [
        "mode": "apiKey", "base_url": "http://example.org/api.php", "api_key": "x",
      ]))
    XCTAssertNil(
      ServerVerbindung(antwort: ["mode": "passkey", "base_url": adresse, "api_key": "x"]))
  }

  func testLaesstSichAblegenUndWiederLesen() throws {
    let verbindung = ServerVerbindung(
      adresse: adresse, apiKey: nil, cfClientId: "erfunden.access", cfClientSecret: "geheim")
    let gelesen = try JSONDecoder().decode(
      ServerVerbindung.self, from: JSONEncoder().encode(verbindung))
    XCTAssertEqual(gelesen, verbindung)
  }
}
