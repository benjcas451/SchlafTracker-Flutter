import XCTest

@testable import Runner

/// Prüft im iOS-Simulator, dass die iPhone-App Anfragen der Apple Watch
/// beantwortet: über die laufende App und über einen eigenen Motor ohne
/// Oberfläche, wie ihn `UhrZentrale` startet, wenn iOS die App nur für die
/// Uhr weckt. Die Tests laufen in der gestarteten App, in der Betriebsart
/// „Lokal“, mit erfundenen Tipps.
///
/// Nicht geprüft ist die Funkstrecke (WatchConnectivity); die Anfragen
/// kommen hier ohne Uhr an derselben Stelle an.
@MainActor
final class UhrZentraleTests: XCTestCase {

  /// Der Motor startet im Debug-Build des Simulators gemächlich.
  private static let wartezeit: TimeInterval = 90

  private func frage(_ zentrale: UhrZentrale, _ anfrage: String) async throws -> [String: Any] {
    let erwartung = expectation(description: anfrage)
    var antwort = ""
    zentrale.anfrage(anfrage) { text in
      antwort = text
      erwartung.fulfill()
    }
    await fulfillment(of: [erwartung], timeout: Self.wartezeit)
    let json = try JSONSerialization.jsonObject(with: Data(antwort.utf8)) as? [String: Any]
    return try XCTUnwrap(json, "keine lesbare Antwort: \(antwort)")
  }

  private func stand(_ antwort: [String: Any]) -> [String: Any]? {
    (antwort["data"] as? [String: Any])?["status"] as? [String: Any]
  }

  func testDieLaufendeAppAntwortetSelbst() async throws {
    let antwort = try await frage(.shared, #"{"action":"verbindung"}"#)
    XCTAssertEqual(antwort["ok"] as? Bool, true, "\(antwort)")
    // Erster Start: Betriebsart „Lokal“, nichts zu übernehmen.
    XCTAssertEqual((antwort["data"] as? [String: Any])?["mode"] as? String, "lokal")
  }

  func testOhneOberflaecheAntwortetEinEigenerMotor() async throws {
    // Eine Zentrale ohne laufende App, wie nach dem Wecken im Hintergrund.
    let ohneApp = UhrZentrale()

    let leer = try await frage(ohneApp, #"{"action":"status"}"#)
    XCTAssertEqual(leer["ok"] as? Bool, true, "\(leer)")
    XCTAssertEqual(stand(leer)?["laeuft"] as? Bool, false)

    let start = try await frage(ohneApp, #"{"action":"start"}"#)
    XCTAssertEqual(start["ok"] as? Bool, true, "\(start)")
    XCTAssertEqual(stand(start)?["laeuft"] as? Bool, true)
    let tipp = try XCTUnwrap((start["data"] as? [String: Any])?["rueckgaengig"] as? [String: Any])
    XCTAssertEqual(tipp["art"] as? String, "start")
    let id = try XCTUnwrap(tipp["id"] as? Int)

    // Dieselbe Datenbank: Die laufende App sieht den Tipp der Uhr.
    let inDerApp = try await frage(.shared, #"{"action":"status"}"#)
    XCTAssertEqual(stand(inDerApp)?["laeuft"] as? Bool, true, "\(inDerApp)")

    // „Rückgängig“ räumt wieder auf.
    let zurueck = try await frage(
      ohneApp, #"{"action":"rueckgaengig","arguments":{"art":"start","id":\#(id)}}"#)
    XCTAssertEqual(zurueck["ok"] as? Bool, true, "\(zurueck)")
    XCTAssertEqual(stand(zurueck)?["laeuft"] as? Bool, false)
  }

  func testUnbekannteAnfrageBekommtEineAntwortMitFehler() async throws {
    let antwort = try await frage(.shared, #"{"action":"tanzen"}"#)
    XCTAssertEqual(antwort["ok"] as? Bool, false)
    XCTAssertNotNil(antwort["error"] as? String)
  }
}
