import XCTest

@testable import SchlafWatch

final class StandTests: XCTestCase {

  func testWachMitSummeVonHeute() {
    let stand = Beispiele.stand(Beispiele.wach)
    XCTAssertNil(stand.laufender)
    XCTAssertEqual(stand.wachSeit, zeit("2026-12-02T13:05:00Z"))
    XCTAssertEqual(stand.heute, Heute(minuten: 580, tagMinuten: 125, schlaefchen: 2))
  }

  func testLaufenderSchlafMitSeinenZaehlern() throws {
    let schlaf = try XCTUnwrap(Beispiele.stand(Beispiele.schlaeft).laufender)
    XCTAssertEqual(schlaf.id, 12)
    XCTAssertEqual(schlaf.beginn, zeit("2026-12-02T19:14:00Z"))
    XCTAssertNil(schlaf.ende)
    XCTAssertFalse(schlaf.ueberfaellig)
    XCTAssertEqual(schlaf.zaehler(.stillen), 2)
    XCTAssertEqual(schlaf.zaehler(.windel), 1)
    XCTAssertEqual(schlaf.zaehler(.sonstiges), 0)
  }

  func testNochKeinEintrag() {
    let stand = Beispiele.stand(Beispiele.leer)
    XCTAssertNil(stand.laufender)
    XCTAssertNil(stand.wachSeit)
    XCTAssertEqual(stand.heute, .leer)
  }

  func testZeitenInUtcMitZWerdenGenausoGelesen() throws {
    let json = Beispiele.json(
      Beispiele.eintrag(3, beginn: "2026-12-01T19:05:00Z", ende: nil, dauer: 0))
    XCTAssertEqual(try XCTUnwrap(Schlaf(json: json)).beginn, zeit("2026-12-01T19:05:00Z"))
  }

  func testOhneIdOderBeginnGibtEsKeinenEintrag() {
    XCTAssertNil(Schlaf(json: nil))
    XCTAssertNil(Schlaf(json: ["beginn": "2026-12-01T19:05:00Z"]))
    XCTAssertNil(Schlaf(json: ["id": 1, "beginn": "gestern"]))
    // Ein Wahrheitswert ist keine id.
    XCTAssertNil(Schlaf(json: ["id": true, "beginn": "2026-12-01T19:05:00Z"]))
  }

  func testRueckgaengigNachDemStartGiltSolangeDieserSchlafLaeuft() {
    let tipp = Rueckgaengig(art: .start, id: 12)
    XCTAssertTrue(tipp.passtZu(Beispiele.stand(Beispiele.schlaeft)))
    XCTAssertFalse(
      Rueckgaengig(art: .start, id: 11).passtZu(Beispiele.stand(Beispiele.schlaeft)))
    XCTAssertFalse(tipp.passtZu(Beispiele.stand(Beispiele.wach)))
    XCTAssertFalse(tipp.passtZu(nil))
  }

  func testRueckgaengigNachDemAufwachenGiltSolangeEsDasLetzteEndeIst() {
    let ende = zeit("2026-12-02T13:05:00Z")
    let tipp = Rueckgaengig(art: .stop, id: 12, ende: ende)
    XCTAssertTrue(tipp.passtZu(Beispiele.stand(Beispiele.wach)))
    // Ein anderes Gerät hat inzwischen einen neuen Schlaf begonnen.
    XCTAssertFalse(tipp.passtZu(Beispiele.stand(Beispiele.schlaeft)))
    // Oder der Schlaf endete anders als von der Uhr getippt.
    let anders = Rueckgaengig(art: .stop, id: 12, ende: ende.addingTimeInterval(60))
    XCTAssertFalse(anders.passtZu(Beispiele.stand(Beispiele.wach)))
  }
}
