import XCTest

@testable import SchlafWatch

final class HandyQuelleTests: XCTestCase {

  private func ok(_ status: String) -> String {
    """
    {"ok": true, "version": 1, "data": {"status": \(status), "rueckgaengig": null,
     "wartend": 0, "meldung": null}}
    """
  }

  func testStatusFragtOhneArgumenteUndLiestDenStand() async throws {
    let funk = FakeFunk(ok(Beispiele.wach))
    let antwort = try await HandyQuelle(funk: funk).stand()

    XCTAssertEqual(funk.anfragen.count, 1)
    XCTAssertEqual(funk.anfragen[0]["action"] as? String, "status")
    XCTAssertNil(funk.anfragen[0]["arguments"])
    XCTAssertNotNil(antwort.stand?.wachSeit)
    XCTAssertNil(antwort.rueckgaengig)
    XCTAssertNil(antwort.meldung)
    XCTAssertEqual(antwort.wartend, 0)
  }

  func testDasIPhoneFuehrtBuchUeberRueckgaengigMeldungUndWartendeTipps() async throws {
    let funk = FakeFunk(
      """
      {"ok": true, "data": {"status": \(Beispiele.schlaeft),
       "rueckgaengig": {"art": "start", "id": -1}, "wartend": 1, "meldung": "Schlaf begonnen"}}
      """)
    let antwort = try await HandyQuelle(funk: funk).start()

    XCTAssertEqual(funk.anfragen[0]["action"] as? String, "start")
    XCTAssertEqual(antwort.rueckgaengig, Rueckgaengig(art: .start, id: -1))
    XCTAssertEqual(antwort.wartend, 1)
    XCTAssertEqual(antwort.meldung, "Schlaf begonnen")
  }

  func testZaehlerUndRueckgaengigSchickenIhreArgumente() async throws {
    let funk = FakeFunk(ok(Beispiele.schlaeft))
    let quelle = HandyQuelle(funk: funk)

    _ = try await quelle.unterbrechung(.windel, schritt: -1)
    _ = try await quelle.zuruecknehmen(Rueckgaengig(art: .stop, id: 12))
    _ = try await quelle.stop()

    XCTAssertEqual(funk.anfragen[0]["action"] as? String, "unterbrechung")
    XCTAssertEqual(funk.argumente(0)["grund"] as? String, "windel")
    XCTAssertEqual(funk.argumente(0)["schritt"] as? Int, -1)
    XCTAssertEqual(funk.anfragen[1]["action"] as? String, "rueckgaengig")
    XCTAssertEqual(funk.argumente(1)["art"] as? String, "stop")
    XCTAssertEqual(funk.argumente(1)["id"] as? Int, 12)
    XCTAssertEqual(funk.anfragen[2]["action"] as? String, "stop")
  }

  func testBeimAusweichenNenntDieUhrDemIPhoneIhrenServer() async throws {
    let adresse = "https://example.org/schlaf-tracker/api.php"
    let funk = FakeFunk(ok(Beispiele.wach))
    let quelle = HandyQuelle(funk: funk, server: adresse)

    _ = try await quelle.stand()
    _ = try await quelle.unterbrechung(.stillen, schritt: 1)

    XCTAssertEqual(funk.argumente(0)["server"] as? String, adresse)
    XCTAssertEqual(funk.argumente(1)["server"] as? String, adresse)
    XCTAssertEqual(funk.argumente(1)["grund"] as? String, "stillen")
  }

  func testFehlerDesIPhonesKommtMitDessenTextUndDemBekanntenStand() async {
    let funk = FakeFunk(
      """
      {"ok": false, "error": "Es läuft kein Schlaf.",
       "data": {"status": \(Beispiele.wach), "rueckgaengig": null, "wartend": 0, "meldung": null}}
      """)
    let fehler = await erwarteFehler(QuelleFehler.self) {
      try await HandyQuelle(funk: funk).unterbrechung(.stillen, schritt: 1)
    }
    XCTAssertEqual(fehler?.text, "Es läuft kein Schlaf.")
    XCTAssertNotNil(fehler?.antwort?.stand?.wachSeit)
  }

  func testFehlerOhneStandUndUnlesbareAntworten() async {
    let ohne = await erwarteFehler(QuelleFehler.self) {
      try await HandyQuelle(funk: FakeFunk(#"{"ok": false, "error": "Unauthorized"}"#)).stand()
    }
    XCTAssertEqual(ohne?.text, "Unauthorized")
    XCTAssertNil(ohne?.antwort)

    let unlesbar = await erwarteFehler(QuelleFehler.self) {
      try await HandyQuelle(funk: FakeFunk("<html>")).stand()
    }
    XCTAssertEqual(unlesbar?.text, "Die Antwort der iPhone-App ist nicht lesbar.")
  }

  func testIstDasIPhoneNichtErreichbarWurdeNichtsGeschickt() async {
    let funk = FakeFunk(ok(Beispiele.wach))
    funk.erreichbar = false
    let fehler = await erwarteFehler(NichtErreicht.self) {
      try await HandyQuelle(funk: funk).start()
    }
    XCTAssertEqual(fehler?.text, WatchFunk.nichtErreichbar)
    XCTAssertTrue(funk.anfragen.isEmpty)
  }

  func testVerbindungLiefertDieRohenDatenZumUebernehmen() async throws {
    let funk = FakeFunk(#"{"ok": true, "data": {"mode": "lokal"}}"#)
    let daten = try await HandyQuelle(funk: funk).verbindung()
    XCTAssertEqual(daten["mode"] as? String, "lokal")
    XCTAssertEqual(funk.anfragen[0]["action"] as? String, "verbindung")
  }
}
