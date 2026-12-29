import SwiftUI
import XCTest

@testable import SchlafWatch

/// Bildschirmfotos der Uhr: zeichnet den Inhalt jeder Ansicht mit erfundenen
/// Daten (`BeispielQuelle`) in der Breite einer Apple Watch mit 45 mm, in
/// normaler und in großer Schrift, und hängt die Bilder an das Testergebnis
/// (im Workflow als Artefakt „bildschirmfotos-uhren“). Dabei prüft der Test
/// den Zustand hinter jeder Ansicht.
///
/// Gezeichnet wird der Inhalt, ohne Uhrzeit und Rundung des Gehäuses.
@MainActor
final class BildschirmfotoTests: XCTestCase {

  /// Breite des Inhalts einer Apple Watch mit 45 mm, in Punkten.
  private static let breite: CGFloat = 198

  private func modell(_ lage: String) async -> UhrModell {
    let modell = UhrModell(beispiel: BeispielQuelle(lage: lage))
    modell.aktualisieren()
    await modell.bereit()
    return modell
  }

  private func foto(_ name: String, grosseSchrift: Bool = false, _ inhalt: some View) throws {
    let renderer = ImageRenderer(
      content:
        inhalt
        .padding(.vertical, 8)
        .frame(width: Self.breite)
        .background(Color.black)
        .dynamicTypeSize(grosseSchrift ? .xxxLarge : .large))
    renderer.scale = 2
    let bild = try XCTUnwrap(renderer.uiImage?.pngData(), "\(name) ließ sich nicht zeichnen")
    let anhang = XCTAttachment(data: bild, uniformTypeIdentifier: "public.png")
    anhang.name = "watch-\(name)\(grosseSchrift ? "-grosse-schrift" : "")"
    anhang.lifetime = .keepAlways
    add(anhang)
  }

  func testWachSchlaeftJetztIstDieHauptaktion() async throws {
    let modell = await modell("wach")
    XCTAssertNotNil(modell.anzeige.stand?.wachSeit)
    XCTAssertNil(modell.anzeige.stand?.laufender)
    try foto("wach", StandInhalt(modell: modell, jetzt: Date()))
    try foto("wach", grosseSchrift: true, StandInhalt(modell: modell, jetzt: Date()))
  }

  func testSchlaeftAufgewachtUndDieDreiZaehler() async throws {
    let modell = await modell("schlaeft")
    XCTAssertEqual(modell.anzeige.stand?.laufender?.zaehler(.stillen), 2)
    try foto("schlaeft", StandInhalt(modell: modell, jetzt: Date()))
    try foto("schlaeft", grosseSchrift: true, StandInhalt(modell: modell, jetzt: Date()))
  }

  func testTippenZaehltUndLaesstSichZuruecknehmen() async throws {
    let modell = await modell("wach")
    modell.schlaeftJetzt()
    modell.zaehlen(.windel, schritt: 1)
    modell.zaehlen(.windel, schritt: 1)
    await modell.bereit()
    XCTAssertEqual(modell.anzeige.stand?.laufender?.zaehler(.windel), 2)
    XCTAssertEqual(modell.anzeige.rueckgaengig?.art, .start)
    try foto("rueckgaengig", StandInhalt(modell: modell, jetzt: Date()))

    modell.rueckgaengigMachen()
    await modell.bereit()
    XCTAssertNil(modell.anzeige.stand?.laufender)
    XCTAssertNil(modell.anzeige.rueckgaengig)
    XCTAssertEqual(modell.anzeige.meldung, "Zurückgenommen")
  }

  func testUeberfaelligHinweisStattHauptaktion() async throws {
    let modell = await modell("ueberfaellig")
    XCTAssertTrue(modell.anzeige.ueberfaellig(jetzt: Date()))
    try foto("ueberfaellig", StandInhalt(modell: modell, jetzt: Date()))
  }

  func testOhneStandFehlerMitErneutVersuchen() async throws {
    let modell = await modell("fehler")
    XCTAssertNil(modell.anzeige.stand)
    XCTAssertEqual(modell.anzeige.fehler, WatchFunk.nichtErreichbar)
    try foto("fehler", StandInhalt(modell: modell, jetzt: Date()))
  }

  func testVerbindungUebernehmen() async throws {
    let modell = await modell("verbindung")
    XCTAssertEqual(modell.statusText, UhrModell.ueberHandy)
    try foto("verbindung", VerbindungInhalt(modell: modell))
  }
}
