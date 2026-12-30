import XCTest

@testable import SchlafWatch

final class AblaufTests: XCTestCase {

  private let schlaeft = Beispiele.stand(Beispiele.schlaeft)
  private let wach = Beispiele.stand(Beispiele.wach)
  private let nieErreicht = NichtErreicht("Der Server ist von der Uhr aus nicht erreichbar.")

  // MARK: - Wegewahl

  func testOhneUebernommeneVerbindungGehtAllesUeberDasIPhone() async throws {
    let handy = FakeQuelle(Antwort(stand: wach))
    let ergebnis = try await Wegewahl(direkt: nil, handy: handy).ausfuehren {
      try await $0.start()
    }
    XCTAssertTrue(ergebnis.ueberHandy)
    XCTAssertNil(ergebnis.hinweis)
    XCTAssertEqual(handy.aufrufe, ["start"])
  }

  func testMitVerbindungGehtEsDirektDasIPhoneBleibtAussenVor() async throws {
    let direkt = FakeQuelle(Antwort(stand: schlaeft))
    let handy = FakeQuelle()
    let ergebnis = try await Wegewahl(direkt: direkt, handy: handy).ausfuehren {
      try await $0.start()
    }
    XCTAssertFalse(ergebnis.ueberHandy)
    XCTAssertTrue(handy.aufrufe.isEmpty)
  }

  func testNieGesendetAusweichenAufDasIPhoneMitHinweis() async throws {
    let direkt = FakeQuelle(fehler: nieErreicht)
    let handy = FakeQuelle(Antwort(stand: schlaeft))
    let ergebnis = try await Wegewahl(direkt: direkt, handy: handy).ausfuehren {
      try await $0.start()
    }
    XCTAssertTrue(ergebnis.ueberHandy)
    XCTAssertEqual(
      ergebnis.hinweis,
      "Der Server ist von der Uhr aus nicht erreichbar. Über das iPhone erledigt.")
    XCTAssertEqual(handy.aufrufe, ["start"])
  }

  func testUnklarerAusgangKeinZweiterVersuch() async {
    // Sonst droht ein doppelter Eintrag.
    let direkt = FakeQuelle(
      fehler: QuelleFehler("Die Verbindung zum Server wurde unterbrochen."))
    let handy = FakeQuelle(Antwort(stand: schlaeft))
    _ = await erwarteFehler(QuelleFehler.self) {
      try await Wegewahl(direkt: direkt, handy: handy).ausfuehren { try await $0.start() }
    }
    XCTAssertTrue(handy.aufrufe.isEmpty)
  }

  func testWederServerNochIPhoneErreichbar() async {
    let direkt = FakeQuelle(fehler: nieErreicht)
    let handy = FakeQuelle(fehler: NichtErreicht(WatchFunk.nichtErreichbar))
    let fehler = await erwarteFehler(QuelleFehler.self) {
      try await Wegewahl(direkt: direkt, handy: handy).ausfuehren { try await $0.stand() }
    }
    XCTAssertEqual(
      fehler?.text,
      "Der Server ist von der Uhr aus nicht erreichbar. Auch das iPhone ist nicht erreichbar.")
  }

  // MARK: - Anzeige

  private func vomIPhone(_ antwort: Antwort) -> Wegewahl.Ergebnis {
    Wegewahl.Ergebnis(antwort: antwort, ueberHandy: true)
  }

  private func direkt(_ antwort: Antwort) -> Wegewahl.Ergebnis {
    Wegewahl.Ergebnis(antwort: antwort, ueberHandy: false)
  }

  func testUeberDasIPhoneGiltDessenRueckgaengigAuchFuerTippsDieNochWarten() {
    // Ein Start ohne Verbindung trägt auf dem iPhone eine vorläufige id.
    let tipp = Rueckgaengig(art: .start, id: -1)
    let mit = Ablauf.nachAntwort(
      Anzeige(), vomIPhone(Antwort(stand: schlaeft, rueckgaengig: tipp, wartend: 1)))
    XCTAssertEqual(mit.rueckgaengig, tipp)
    XCTAssertEqual(mit.wartend, 1)

    // Nachgereicht: Das iPhone nennt den Tipp jetzt mit der id des Servers.
    let danach = Ablauf.nachAntwort(
      mit, vomIPhone(Antwort(stand: schlaeft, rueckgaengig: Rueckgaengig(art: .start, id: 12))))
    XCTAssertEqual(danach.rueckgaengig?.id, 12)
    XCTAssertEqual(danach.wartend, 0)
  }

  func testStartetDieIPhoneAppNeuBleibtRueckgaengigSolangeDerStandPasst() {
    let tipp = Rueckgaengig(art: .start, id: 12)
    let nachStart = Ablauf.nachAntwort(
      Anzeige(), vomIPhone(Antwort(stand: schlaeft, rueckgaengig: tipp)))

    // Die neu gestartete App weiß von dem Tipp nichts mehr.
    let spaeter = Ablauf.nachAntwort(nachStart, vomIPhone(Antwort(stand: schlaeft)))
    XCTAssertEqual(spaeter.rueckgaengig, tipp)

    // Hat inzwischen jemand „Aufgewacht“ getippt, ist er überholt.
    XCTAssertNil(Ablauf.nachAntwort(spaeter, vomIPhone(Antwort(stand: wach))).rueckgaengig)
  }

  func testNachAufgewachtMerktSichDieUhrDasEndeAusDemStandDesIPhones() {
    let tipp = Rueckgaengig(art: .stop, id: 12)
    let nachStop = Ablauf.nachAntwort(
      Anzeige(stand: schlaeft), vomIPhone(Antwort(stand: wach, rueckgaengig: tipp)))
    XCTAssertEqual(nachStop.rueckgaengig?.ende, wach.wachSeit)

    // Auch dieser Tipp übersteht einen Neustart der iPhone-App …
    let spaeter = Ablauf.nachAntwort(nachStop, vomIPhone(Antwort(stand: wach)))
    XCTAssertEqual(spaeter.rueckgaengig?.id, 12)
    // … aber keinen neuen Schlaf.
    XCTAssertNil(Ablauf.nachAntwort(spaeter, vomIPhone(Antwort(stand: schlaeft))).rueckgaengig)
  }

  func testDirektBleibtDerTippSolangeDerStandZuIhmPasst() {
    let tipp = Rueckgaengig(art: .start, id: 12)
    let nachStart = Ablauf.nachAntwort(
      Anzeige(), direkt(Antwort(stand: schlaeft, rueckgaengig: tipp)))
    XCTAssertEqual(nachStart.rueckgaengig, tipp)

    // Ein Zähler-Tipp ändert daran nichts.
    let nachZaehler = Ablauf.nachAntwort(nachStart, direkt(Antwort(stand: schlaeft)))
    XCTAssertEqual(nachZaehler.rueckgaengig, tipp)

    // Das andere Gerät hat „Aufgewacht“ getippt: Der Tipp ist überholt.
    let nachAnderem = Ablauf.nachAntwort(nachZaehler, direkt(Antwort(stand: wach)))
    XCTAssertNil(nachAnderem.rueckgaengig)
  }

  func testNachDemZuruecknehmenIstNichtsMehrZurueckzunehmen() {
    let vorher = Anzeige(stand: schlaeft, rueckgaengig: Rueckgaengig(art: .start, id: 12))
    let danach = Ablauf.nachAntwort(
      vorher, direkt(Antwort(stand: wach, meldung: "Zurückgenommen")))
    XCTAssertNil(danach.rueckgaengig)
    XCTAssertEqual(danach.meldung, "Zurückgenommen")
  }

  func testMeldungUndHinweisDesAusweichensStehenUntereinander() {
    let ergebnis = Wegewahl.Ergebnis(
      antwort: Antwort(stand: wach, meldung: "Aufgewacht nach 45 Min"),
      ueberHandy: true, hinweis: "Über das iPhone erledigt.")
    XCTAssertEqual(
      Ablauf.nachAntwort(Anzeige(), ergebnis).meldung,
      "Aufgewacht nach 45 Min\nÜber das iPhone erledigt.")
  }

  func testEineAntwortLoeschtDenAltenFehlerEinFehlerBehaeltDenStand() {
    let mitFehler = Ablauf.nachFehler(
      Anzeige(stand: wach), NichtErreicht("Das iPhone ist nicht erreichbar."))
    XCTAssertEqual(mitFehler.fehler, "Das iPhone ist nicht erreichbar.")
    XCTAssertEqual(mitFehler.stand, wach)

    XCTAssertNil(Ablauf.nachAntwort(mitFehler, vomIPhone(Antwort(stand: wach))).fehler)
  }

  func testLehntDasIPhoneAbGiltDerStandDenEsMitschickt() {
    let vorher = Anzeige(stand: schlaeft, rueckgaengig: Rueckgaengig(art: .start, id: 12))
    let danach = Ablauf.nachFehler(
      vorher, QuelleFehler("Es läuft kein Schlaf.", antwort: Antwort(stand: wach)))
    XCTAssertEqual(danach.fehler, "Es läuft kein Schlaf.")
    XCTAssertEqual(danach.stand, wach)
    XCTAssertNil(danach.rueckgaengig)
  }

  func testUnerwartetesBekommtEinenEigenenSatz() {
    struct Sonstiges: Error {}
    XCTAssertEqual(Ablauf.nachFehler(Anzeige(), Sonstiges()).fehler, Ablauf.unerwartet)
  }

  func testDieDauerLaeuftMitDerUhrUndEndetBei24Stunden() throws {
    let anzeige = Anzeige(stand: schlaeft)
    let beginn = try XCTUnwrap(schlaeft.laufender).beginn

    XCTAssertEqual(anzeige.schlafMinuten(jetzt: beginn.addingTimeInterval(70 * 60)), 70)
    XCTAssertFalse(anzeige.ueberfaellig(jetzt: beginn.addingTimeInterval(24 * 3600)))
    XCTAssertTrue(anzeige.ueberfaellig(jetzt: beginn.addingTimeInterval(24 * 3600 + 60)))
    XCTAssertEqual(anzeige.schlafMinuten(jetzt: beginn.addingTimeInterval(30 * 3600)), 1440)
    XCTAssertNil(anzeige.wachMinuten(jetzt: beginn))

    let wachSeit = try XCTUnwrap(wach.wachSeit)
    XCTAssertEqual(
      Anzeige(stand: wach).wachMinuten(jetzt: wachSeit.addingTimeInterval(125 * 60)), 125)
  }
}
