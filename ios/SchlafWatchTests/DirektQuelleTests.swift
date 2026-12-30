import XCTest

@testable import SchlafWatch

final class DirektQuelleTests: XCTestCase {

  private let adresse = "https://example.org/schlaf-tracker/api.php"

  private func ok(_ text: String) -> HttpAntwort { HttpAntwort(status: 200, text: text) }

  private func geschrieben(_ eintrag: String) -> HttpAntwort {
    ok(#"{"ok": true, "eintrag": \#(eintrag)}"#)
  }

  private func quelle(_ http: FakeHttp) -> DirektQuelle {
    DirektQuelle(adresse: adresse, http: http)
  }

  func testStatusHaengtDieAktionAnDieAdresseDerApiPhp() async throws {
    let http = FakeHttp(ok(Beispiele.wach))
    let antwort = try await quelle(http).stand()

    XCTAssertEqual(http.adressen, ["\(adresse)?action=status"])
    XCTAssertEqual(antwort.stand?.wachSeit, zeit("2026-12-02T13:05:00Z"))
    XCTAssertNil(antwort.rueckgaengig)
  }

  func testSchlaeftJetztBeginntLaedtDenStandUndMerktSichRueckgaengig() async throws {
    let http = FakeHttp(
      geschrieben(Beispiele.eintrag(12, beginn: "2026-12-02T20:14:00+01:00", ende: nil, dauer: 0)),
      ok(Beispiele.schlaeft))
    let antwort = try await quelle(http).start()

    XCTAssertEqual(http.aufrufe, ["POST start", "GET status"])
    XCTAssertNil(http.koerper[0])
    XCTAssertEqual(antwort.rueckgaengig, Rueckgaengig(art: .start, id: 12))
    XCTAssertEqual(antwort.stand?.laufender?.id, 12)
  }

  func testAufgewachtSagtDieDauerUndMerktSichDasEnde() async throws {
    let http = FakeHttp(
      geschrieben(
        Beispiele.eintrag(
          12, beginn: "2026-12-02T12:55:00+01:00", ende: "2026-12-02T14:05:00+01:00", dauer: 70)),
      ok(Beispiele.wach))
    let antwort = try await quelle(http).stop()

    XCTAssertEqual(http.aufrufe, ["POST stop", "GET status"])
    XCTAssertEqual(antwort.meldung, "Aufgewacht nach 1 Std 10 Min")
    XCTAssertEqual(
      antwort.rueckgaengig,
      Rueckgaengig(art: .stop, id: 12, ende: zeit("2026-12-02T13:05:00Z")))
    // Genau dieser Tipp passt zum neuen Stand und lässt sich zurücknehmen.
    XCTAssertEqual(antwort.rueckgaengig?.passtZu(antwort.stand), true)
  }

  func testZaehlerSchicktGrundUndSchritt() async throws {
    let http = FakeHttp(
      geschrieben(Beispiele.eintrag(12, beginn: "2026-12-02T20:14:00+01:00", ende: nil, dauer: 70)),
      ok(Beispiele.schlaeft))
    _ = try await quelle(http).unterbrechung(.stillen, schritt: 1)

    XCTAssertEqual(http.aufrufe, ["POST unterbrechung", "GET status"])
    XCTAssertEqual(http.koerper[0]?["grund"] as? String, "stillen")
    XCTAssertEqual(http.koerper[0]?["schritt"] as? Int, 1)
  }

  func testRueckgaengigNachDemStartLoeschtDenEintrag() async throws {
    let http = FakeHttp(ok(#"{"ok": true, "removed": 12}"#), ok(Beispiele.wach))
    let antwort = try await quelle(http).zuruecknehmen(Rueckgaengig(art: .start, id: 12))

    XCTAssertEqual(http.aufrufe, ["POST delete", "GET status"])
    XCTAssertEqual(http.koerper[0]?["id"] as? Int, 12)
    XCTAssertEqual(antwort.meldung, "Zurückgenommen")
  }

  func testRueckgaengigNachDemAufwachenOeffnetDenEintragWieder() async throws {
    let http = FakeHttp(
      geschrieben(Beispiele.eintrag(12, beginn: "2026-12-02T20:14:00+01:00", ende: nil, dauer: 70)),
      ok(Beispiele.schlaeft))
    let antwort = try await quelle(http).zuruecknehmen(Rueckgaengig(art: .stop, id: 12))

    XCTAssertEqual(http.aufrufe, ["POST update", "GET status"])
    XCTAssertEqual(http.koerper[0]?["id"] as? Int, 12)
    // "ende": null öffnet den Eintrag; das Feld muss ausdrücklich dastehen.
    XCTAssertTrue(http.koerper[0]?["ende"] is NSNull)
    XCTAssertEqual(antwort.meldung, "Schläft weiter")
  }

  func test409LaedtDenStandNeuUndSagtEs() async throws {
    let http = FakeHttp(
      HttpAntwort(status: 409, text: #"{"error": "Es läuft bereits ein Schlaf."}"#),
      ok(Beispiele.schlaeft))
    let antwort = try await quelle(http).start()

    XCTAssertEqual(http.aufrufe, ["POST start", "GET status"])
    XCTAssertEqual(antwort.meldung, "Es läuft bereits ein Schlaf. Der Stand wurde neu geladen.")
    XCTAssertNil(antwort.rueckgaengig)
    XCTAssertEqual(antwort.stand?.laufender?.id, 12)
  }

  func testFehlertextDesServersWirdGezeigt() async {
    let http = FakeHttp(
      HttpAntwort(status: 400, text: #"{"error": "Das Ende liegt in der Zukunft."}"#))
    let fehler = await erwarteFehler(QuelleFehler.self) { try await self.quelle(http).stop() }
    XCTAssertEqual(fehler?.text, "Das Ende liegt in der Zukunft.")
  }

  func testAbgelehnteAnmeldungFuehrtZurueckZumIPhone() async {
    let http = FakeHttp(HttpAntwort(status: 401, text: #"{"error": "Unauthorized"}"#))
    let fehler = await erwarteFehler(QuelleFehler.self) { try await self.quelle(http).stand() }
    XCTAssertEqual(
      fehler?.text,
      "Die Anmeldung wurde abgelehnt (401). Bitte die Verbindung am iPhone prüfen und "
        + "auf der Uhr neu übernehmen.")
  }

  func testCloudflareAccessAmRandHeisstDerServerHatNichtsGesehen() async {
    let anmeldung = HttpAntwort(
      status: 302, text: "", ziel: "https://team.cloudflareaccess.com/cdn-cgi/access/login")
    _ = await erwarteFehler(NichtErreicht.self) {
      try await self.quelle(FakeHttp(anmeldung)).start()
    }
    let verboten = HttpAntwort(status: 403, text: "<html>", ueberCloudflare: true)
    _ = await erwarteFehler(NichtErreicht.self) {
      try await self.quelle(FakeHttp(verboten)).start()
    }
    // Ein 403 der Schnittstelle selbst ist dagegen eine Antwort des Servers.
    let vomServer = HttpAntwort(
      status: 403, text: #"{"error": "Forbidden"}"#, ueberCloudflare: true)
    _ = await erwarteFehler(QuelleFehler.self) {
      try await self.quelle(FakeHttp(vomServer)).start()
    }
  }

  func testKeinJsonUndAndereWeiterleitungenSindFehler() async {
    let keinJson = await erwarteFehler(QuelleFehler.self) {
      try await self.quelle(FakeHttp(HttpAntwort(status: 200, text: "<html>Wartung</html>")))
        .stand()
    }
    XCTAssertEqual(keinJson?.text, "Die Antwort des Servers war kein JSON.")

    let weiter = await erwarteFehler(QuelleFehler.self) {
      try await self.quelle(
        FakeHttp(HttpAntwort(status: 301, text: "", ziel: "https://example.org/neu"))
      ).stand()
    }
    XCTAssertEqual(weiter?.text, "Der Server leitet weiter (301).")

    let kaputt = await erwarteFehler(QuelleFehler.self) {
      try await self.quelle(FakeHttp(HttpAntwort(status: 500, text: ""))).stand()
    }
    XCTAssertEqual(kaputt?.text, "Der Server meldet einen Fehler (500).")
  }
}
