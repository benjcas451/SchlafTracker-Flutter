import XCTest

@testable import SchlafWatch

final class TexteTests: XCTestCase {

  func testDauerImWortlautDerIPhoneApp() {
    XCTAssertEqual(Texte.dauer(0), "0 Min")
    XCTAssertEqual(Texte.dauer(45), "45 Min")
    XCTAssertEqual(Texte.dauer(120), "2 Std")
    XCTAssertEqual(Texte.dauer(580), "9 Std 40 Min")
    XCTAssertEqual(Texte.dauer(-5), "0 Min")
  }

  func testMinutenZwischenZweiZeitpunktenSindNieNegativ() {
    let beginn = zeit("2026-12-02T13:00:00Z")
    XCTAssertEqual(Texte.minutenZwischen(beginn, zeit("2026-12-02T14:10:59Z")), 70)
    XCTAssertEqual(Texte.minutenZwischen(beginn, zeit("2026-12-02T12:00:00Z")), 0)
  }

  func testHeuteNurDieUhrzeitInBerlinerZeit() {
    // 13:14 UTC ist im Winter 14:14 in Berlin.
    XCTAssertEqual(
      Texte.zeitMitTag(zeit("2026-12-02T13:14:00Z"), jetzt: zeit("2026-12-02T14:00:00Z")),
      "14:14")
    // Im Sommer sind es zwei Stunden.
    XCTAssertEqual(
      Texte.zeitMitTag(zeit("2026-07-01T18:05:00Z"), jetzt: zeit("2026-07-01T19:00:00Z")),
      "20:05")
  }

  func testAnAnderenTagenMitWochentagUndDatum() {
    XCTAssertEqual(
      Texte.zeitMitTag(zeit("2026-12-21T19:14:00Z"), jetzt: zeit("2026-12-22T07:00:00Z")),
      "Mo., 21.12., 20:14")
  }

  func testDerTagWechseltUmMitternachtInBerlinNichtInUtc() {
    // 23:30 UTC am 1. ist in Berlin schon der 2. Dezember.
    let jetzt = zeit("2026-12-01T23:30:00Z")
    XCTAssertEqual(Texte.zeitMitTag(zeit("2026-12-01T23:10:00Z"), jetzt: jetzt), "00:10")
    XCTAssertEqual(
      Texte.zeitMitTag(zeit("2026-12-01T22:50:00Z"), jetzt: jetzt), "Di., 01.12., 23:50")
  }
}
