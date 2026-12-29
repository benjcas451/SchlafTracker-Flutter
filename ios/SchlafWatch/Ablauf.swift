import Foundation

/// Wählt den Weg einer Anfrage: Hat die Uhr eine Verbindung übernommen, geht
/// sie direkt zum Server. Erreicht sie ihn nachweislich nicht
/// (`NichtErreicht`), weicht sie auf das iPhone aus; dann wurde nichts
/// geschrieben und der zweite Versuch ist gefahrlos.
struct Wegewahl {
  let direkt: SchlafQuelle?
  let handy: SchlafQuelle

  struct Ergebnis {
    let antwort: Antwort
    /// Die Antwort kommt vom iPhone; es führt selbst Buch über „Rückgängig“.
    let ueberHandy: Bool
    /// Hinweis, wenn ausgewichen wurde.
    var hinweis: String? = nil
  }

  func ausfuehren(_ aktion: (SchlafQuelle) async throws -> Antwort) async throws -> Ergebnis {
    guard let direkt else {
      return Ergebnis(antwort: try await aktion(handy), ueberHandy: true)
    }
    let grund: String
    do {
      return Ergebnis(antwort: try await aktion(direkt), ueberHandy: false)
    } catch let nie as NichtErreicht {
      grund = nie.text
    }
    do {
      return Ergebnis(
        antwort: try await aktion(handy), ueberHandy: true,
        hinweis: "\(grund) Über das iPhone erledigt.")
    } catch is NichtErreicht {
      throw QuelleFehler("\(grund) Auch das iPhone ist nicht erreichbar.")
    }
  }
}

/// Was die Oberfläche der Uhr zeigt.
struct Anzeige: Equatable {
  /// `nil`, solange nichts geladen ist.
  var stand: Stand? = nil
  var rueckgaengig: Rueckgaengig? = nil
  /// Tipps, die auf dem iPhone auf die Verbindung zum Server warten.
  var wartend = 0
  /// Kurzer Hinweis unter dem Stand.
  var meldung: String? = nil
  var fehler: String? = nil

  /// Der laufende Schlaf ist überfällig: Das Ende trägt man am iPhone ein.
  func ueberfaellig(jetzt: Date) -> Bool {
    guard let schlaf = stand?.laufender else { return false }
    return schlaf.ueberfaellig
      || Texte.minutenZwischen(schlaf.beginn, jetzt) > Texte.maxMinuten
  }

  /// Minuten des laufenden Schlafs bis jetzt, höchstens 1440.
  func schlafMinuten(jetzt: Date) -> Int {
    guard let schlaf = stand?.laufender else { return 0 }
    return min(Texte.maxMinuten, Texte.minutenZwischen(schlaf.beginn, jetzt))
  }

  /// Minuten seit dem Aufwachen; `nil`, wenn es kein „seit“ gibt.
  func wachMinuten(jetzt: Date) -> Int? {
    stand?.wachSeit.map { Texte.minutenZwischen($0, jetzt) }
  }
}

/// Führt Antworten und Fehler der Quellen in die `Anzeige` über.
enum Ablauf {

  static let unerwartet = "Das hat nicht geklappt. Bitte noch einmal versuchen."

  static func nachAntwort(_ bisher: Anzeige, _ ergebnis: Wegewahl.Ergebnis) -> Anzeige {
    let antwort = ergebnis.antwort
    let stand = antwort.stand ?? bisher.stand
    let meldung = [antwort.meldung, ergebnis.hinweis].compactMap { $0 }.joined(separator: "\n")
    return Anzeige(
      stand: stand,
      rueckgaengig: tipp(bisher, antwort.rueckgaengig, stand, vomHandy: ergebnis.ueberHandy),
      wartend: antwort.wartend,
      meldung: meldung.isEmpty ? nil : meldung,
      fehler: nil)
  }

  static func nachFehler(_ bisher: Anzeige, _ fehler: Error) -> Anzeige {
    let text: String
    var bekannt: Antwort?
    switch fehler {
    case let quelle as QuelleFehler:
      text = quelle.text
      bekannt = quelle.antwort
    case let nie as NichtErreicht:
      text = nie.text
    default:
      text = unerwartet
    }
    guard let bekannt else {
      var neu = bisher
      neu.meldung = nil
      neu.fehler = text
      return neu
    }
    // Das iPhone hat abgelehnt und den Stand mitgeschickt, den es kennt.
    let stand = bekannt.stand ?? bisher.stand
    return Anzeige(
      stand: stand,
      rueckgaengig: tipp(bisher, bekannt.rueckgaengig, stand, vomHandy: true),
      wartend: bekannt.wartend,
      meldung: bekannt.meldung,
      fehler: text)
  }

  /// Welcher Tipp sich nach einer Antwort zurücknehmen lässt.
  ///
  /// Nennt das iPhone einen, gilt der: Es führt Buch, auch über Tipps, die
  /// noch auf den Server warten. Sonst bleibt der bisherige, solange der
  /// Stand zu ihm passt. So übersteht „Rückgängig“ auf der Uhr, dass die
  /// iPhone-App inzwischen neu gestartet ist, und verschwindet, sobald ein
  /// anderes Gerät dazwischen getippt hat.
  private static func tipp(
    _ bisher: Anzeige, _ genannt: Rueckgaengig?, _ stand: Stand?, vomHandy: Bool
  ) -> Rueckgaengig? {
    let neu = genannt?.mitEnde(aus: stand)
    if vomHandy, let neu { return neu }
    guard let tipp = neu ?? bisher.rueckgaengig, tipp.passtZu(stand) else { return nil }
    return tipp
  }
}
