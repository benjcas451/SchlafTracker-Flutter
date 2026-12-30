import SwiftUI

// Aufbau nach dem Design Guide „Minze & Honig“ (Abschnitt 12, „Uhren“):
// Dunkel-Rollen und Figtree aus MhUhr.swift, Flächen neutral, Farbe nur als
// Signal. Die Datenfarbe trägt allein das kleine Symbol über dem Zustand
// (Schlaf in Minze, wach in Honig); daneben sagt der Text dasselbe. Je
// Ansicht gibt es genau eine Hauptaktion, alles andere ist Fläche mit
// Haarlinie oder Text. Symbole sind die Liniensymbole des Guides.

/// Womit die App öffnet; außer `stand` nur für Bildschirmfotos.
enum StartAnsicht {
  case stand, verbindung
}

struct ContentView: View {
  @EnvironmentObject private var modell: UhrModell
  @Environment(\.scenePhase) private var scenePhase
  @State private var zeigtVerbindung: Bool

  /// So oft läuft die Anzeige „seit …“ weiter.
  private static let takt: TimeInterval = 15

  init(start: StartAnsicht = .stand) {
    _zeigtVerbindung = State(initialValue: start == .verbindung)
  }

  var body: some View {
    NavigationStack {
      // „seit 2 Std 5 Min“ rechnet die Anzeige mit der Uhr; hier nur neu zeichnen.
      TimelineView(.periodic(from: .now, by: Self.takt)) { zeit in
        ScrollView {
          StandInhalt(modell: modell, jetzt: zeit.date) { zeigtVerbindung = true }
            .padding(.horizontal, 2)
        }
      }
      .navigationTitle("Schläfchen")
      .navigationBarTitleDisplayMode(.inline)
      .sheet(isPresented: $zeigtVerbindung) {
        ScrollView {
          VerbindungInhalt(modell: modell)
            .padding(.horizontal, 2)
        }
        // Ruhiger schwarzer Grund statt der durchscheinenden Hauptansicht.
        .presentationBackground(Color.black)
      }
      // Beim Öffnen und bei jeder Rückkehr neu laden: Die Uhr merkt sich
      // nichts, und iPhone oder ein zweites Gerät können getippt haben.
      .task { modell.aktualisieren() }
      .onChange(of: scenePhase) { alt, neu in
        if neu == .active, alt != .active { modell.aktualisieren() }
      }
    }
  }
}

// MARK: - Stand

/// Der Inhalt der Hauptansicht: Zustand, die eine Hauptaktion, Rückgängig,
/// die drei Zähler und die Summe von heute.
struct StandInhalt: View {
  @ObservedObject var modell: UhrModell
  let jetzt: Date
  var onVerbindung: () -> Void = {}

  var body: some View {
    let anzeige = modell.anzeige
    VStack(spacing: 8) {
      if let stand = anzeige.stand {
        let ueberfaellig = anzeige.ueberfaellig(jetzt: jetzt)

        Zustand(anzeige: anzeige, jetzt: jetzt, ueberfaellig: ueberfaellig)

        if ueberfaellig {
          Hinweis(
            text: "Der Schlaf läuft seit über 24 Stunden. Vermutlich fehlt das Ende. "
              + "Bitte am iPhone eintragen.",
            symbol: "MhAlert", farbe: MhUhr.warningFg)
        } else if stand.laufender == nil {
          Button("Schläft jetzt") { modell.schlaeftJetzt() }
            .buttonStyle(MhHauptaktion())
            .disabled(modell.beschaeftigt)
        } else {
          Button("Aufgewacht") { modell.aufgewacht() }
            .buttonStyle(MhHauptaktion())
            .disabled(modell.beschaeftigt)
        }

        if let tipp = anzeige.rueckgaengig {
          VStack(spacing: 0) {
            Text(tipp.hinweis)
              .font(.mhKlein)
              .foregroundStyle(MhUhr.textSecondary)
            Button {
              modell.rueckgaengigMachen()
            } label: {
              MhBeschriftung(text: "Rückgängig", symbol: "MhUndo")
            }
            .buttonStyle(MhTextaktion(farbe: MhUhr.danger))
            .disabled(modell.beschaeftigt)
          }
        }

        if let fehler = anzeige.fehler {
          Fehler(text: fehler, laedt: modell.laedt) { modell.aktualisieren() }
        }

        if let meldung = anzeige.meldung {
          Text(meldung)
            .font(.mhKlein)
            .foregroundStyle(MhUhr.textSecondary)
            .multilineTextAlignment(.center)
        }

        if anzeige.wartend > 0 {
          Hinweis(
            text: anzeige.wartend == 1
              ? "1 Tipp wartet auf dem iPhone auf Verbindung."
              : "\(anzeige.wartend) Tipps warten auf dem iPhone auf Verbindung.",
            symbol: "MhCloudOff", farbe: MhUhr.warningFg)
        }

        // Die drei Zähler am laufenden Schlaf. Jeder Tipp speichert sofort.
        if let laufender = stand.laufender, !ueberfaellig {
          Gruppenlabel(text: "Unterbrechungen")
          ForEach(Grund.allCases) { grund in
            Zaehler(name: grund.anzeige, wert: laufender.zaehler(grund)) { schritt in
              modell.zaehlen(grund, schritt: schritt)
            }
          }
        }

        HeuteZeile(heute: stand.heute)
      } else if let fehler = anzeige.fehler {
        // Noch kein Stand: der Fehler mit „Erneut versuchen“.
        Fehler(text: fehler, laedt: modell.laedt) { modell.aktualisieren() }
      } else {
        ProgressView()
          .tint(MhUhr.primary)
          .frame(maxWidth: .infinity, minHeight: 64)
          .accessibilityLabel("Lädt")
      }

      Button {
        modell.aktualisieren()
      } label: {
        MhBeschriftung(text: "Aktualisieren", symbol: "MhRefresh")
      }
      .buttonStyle(MhNebenaktion())
      .disabled(modell.laedt)
      .padding(.top, 4)

      // Zeigt den Weg („Über iPhone“ oder „Direkt · …“) und führt zum
      // Übernehmen der Verbindung.
      Button(action: onVerbindung) {
        MhBeschriftung(
          text: modell.statusText, symbol: modell.verbindung == nil ? "MhCloudOff" : "MhCloud")
      }
      .buttonStyle(MhNebenaktion())
      .accessibilityLabel("Verbindung: \(modell.statusText)")
    }
    .frame(maxWidth: .infinity)
  }
}

/// „Schläft seit 20:14“ bzw. „Wach seit 14:05“ mit der mitlaufenden Dauer
/// darunter: groß, dünn, in Textfarbe.
private struct Zustand: View {
  let anzeige: Anzeige
  let jetzt: Date
  let ueberfaellig: Bool

  private var texte: (label: String, dauer: String?) {
    if let laufender = anzeige.stand?.laufender {
      return (
        "Schläft seit \(Texte.zeitMitTag(laufender.beginn, jetzt: jetzt))",
        ueberfaellig ? nil : Texte.dauer(anzeige.schlafMinuten(jetzt: jetzt))
      )
    }
    if let wachSeit = anzeige.stand?.wachSeit {
      return (
        "Wach seit \(Texte.zeitMitTag(wachSeit, jetzt: jetzt))",
        Texte.dauer(anzeige.wachMinuten(jetzt: jetzt) ?? 0)
      )
    }
    return ("Noch kein Eintrag", nil)
  }

  var body: some View {
    let schlaeft = anzeige.stand?.laufender != nil
    VStack(spacing: 1) {
      // Kleines Signal für den Zustand; der Text darunter sagt dasselbe.
      MhSymbol(name: schlaeft ? "MhSleep" : "MhSun", groesse: 22)
        .foregroundStyle(schlaeft ? MhUhr.data1 : MhUhr.data2)
      Text(texte.label)
        .font(.mhKlein)
        .foregroundStyle(MhUhr.textSecondary)
        .multilineTextAlignment(.center)
      if let dauer = texte.dauer {
        Text(dauer.einheitenZusammen)
          .font(.mhZahl)
          .foregroundStyle(MhUhr.textStrong)
          .multilineTextAlignment(.center)
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
  }
}

/// Zähler mit Minus und Plus auf neutraler Fläche mit Haarlinie. Minus ist
/// bei 0 gesperrt, Plus bei 20; beide Tippflächen sind 44 pt groß.
private struct Zaehler: View {
  let name: String
  let wert: Int
  let onSchritt: (Int) -> Void

  var body: some View {
    HStack(spacing: 0) {
      knopf("MhMinus", "\(name): eine weniger", aktiv: wert > 0, farbe: MhUhr.textStrong) {
        onSchritt(-1)
      }
      VStack(spacing: 0) {
        Text(name)
          .font(.mhKlein)
          .foregroundStyle(MhUhr.textSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        Text("\(wert)")
          .font(.mhWert)
          .foregroundStyle(MhUhr.textStrong)
      }
      .frame(maxWidth: .infinity)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(name)
      .accessibilityValue("\(wert)")
      knopf("MhPlus", "\(name): eine mehr", aktiv: wert < 20, farbe: MhUhr.primary) {
        onSchritt(1)
      }
    }
    .frame(minHeight: 50)
    .background(MhUhr.surface, in: RoundedRectangle(cornerRadius: MhUhr.radiusLg))
    .overlay(
      RoundedRectangle(cornerRadius: MhUhr.radiusLg)
        .strokeBorder(MhUhr.border, lineWidth: MhUhr.linie))
  }

  private func knopf(
    _ symbol: String, _ beschreibung: String, aktiv: Bool, farbe: Color,
    _ aktion: @escaping () -> Void
  ) -> some View {
    Button(action: aktion) {
      MhSymbol(name: symbol, groesse: 20)
        .foregroundStyle(aktiv ? farbe : MhUhr.textDisabled)
        .frame(width: MhUhr.tippflaeche, height: MhUhr.tippflaeche)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!aktiv)
    .accessibilityLabel(beschreibung)
  }
}

/// „Heute 9 Std 40 Min“, darunter der Anteil am Tag.
private struct HeuteZeile: View {
  let heute: Heute

  var body: some View {
    VStack(spacing: 1) {
      if heute.minuten <= 0 {
        Text("Heute noch kein Schlaf eingetragen")
          .font(.mhKlein)
          .foregroundStyle(MhUhr.textSecondary)
          .multilineTextAlignment(.center)
      } else {
        Gruppenlabel(text: "Heute")
        Text(Texte.dauer(heute.minuten))
          .font(.mhLabel)
          .foregroundStyle(MhUhr.textStrong)
        if heute.tagMinuten > 0 {
          Text(
            "davon am Tag \(Texte.dauer(heute.tagMinuten).zusammen) "
              + "(\(heute.schlaefchen)\(fest)Schläfchen)"
          )
          .font(.mhKlein)
          .foregroundStyle(MhUhr.textSecondary)
          .multilineTextAlignment(.center)
        }
      }
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Verbindung

/// Übernimmt die auf dem iPhone eingerichtete Verbindung zum Server, damit
/// die Uhr danach auch ohne iPhone in der Nähe tippen kann.
struct VerbindungInhalt: View {
  @ObservedObject var modell: UhrModell

  var body: some View {
    let direkt = modell.verbindung != nil
    VStack(spacing: 8) {
      Text("Verbindung")
        .font(.mhTitel)
        .foregroundStyle(MhUhr.textStrong)
        .accessibilityAddTraits(.isHeader)

      Text(modell.statusText)
        .font(.mhLabel)
        .foregroundStyle(direkt ? MhUhr.textGreen : MhUhr.textSecondary)

      Text(
        direkt
          ? "Die Uhr spricht selbst mit dem Server. Erreicht sie ihn nicht, nimmt sie "
            + "den Weg über das iPhone."
          : "Alles läuft über das iPhone. Ist dort ein Server eingerichtet, kann die "
            + "Uhr dessen Verbindung übernehmen."
      )
      .font(.mhKlein)
      .foregroundStyle(MhUhr.textSecondary)
      .multilineTextAlignment(.center)

      if let fehler = modell.verbindungFehler {
        Text(fehler)
          .font(.mhKlein)
          .foregroundStyle(MhUhr.danger)
          .multilineTextAlignment(.center)
      }

      Button {
        modell.verbindungUebernehmen()
      } label: {
        MhBeschriftung(text: direkt ? "Neu übernehmen" : "Übernehmen", symbol: "MhDownload")
      }
      .buttonStyle(MhHauptaktion())
      .disabled(modell.beschaeftigt)

      if direkt {
        Button {
          modell.verbindungEntfernen()
        } label: {
          MhBeschriftung(text: "Entfernen", symbol: "MhTrash")
        }
        .buttonStyle(MhTextaktion(farbe: MhUhr.danger))
        .disabled(modell.beschaeftigt)
      }
    }
    .frame(maxWidth: .infinity)
  }
}

// MARK: - Bausteine

/// Geschütztes Leerzeichen: hält Zahl und Einheit in einer Zeile.
private let fest = "\u{00A0}"

extension String {
  /// „1 Std 10 Min“ bricht bei großer Schrift nur zwischen Stunden und Minuten um.
  fileprivate var einheitenZusammen: String {
    replacingOccurrences(of: " Std", with: "\(fest)Std")
      .replacingOccurrences(of: " Min", with: "\(fest)Min")
  }

  fileprivate var zusammen: String { replacingOccurrences(of: " ", with: fest) }
}

/// Liniensymbol aus dem Design Guide (Assets, Vorlagenbild); die Farbe kommt
/// vom Text daneben. Es wächst mit der Textgröße mit.
struct MhSymbol: View {
  let name: String
  let groesse: CGFloat
  @ScaledMetric(relativeTo: .body) private var faktor: CGFloat = 1

  var body: some View {
    Image(name)
      .renderingMode(.template)
      .resizable()
      .scaledToFit()
      .frame(width: groesse * min(faktor, 1.5), height: groesse * min(faktor, 1.5))
      .accessibilityHidden(true)
  }
}

/// Text mit Symbol davor, für Knöpfe.
struct MhBeschriftung: View {
  let text: String
  let symbol: String

  var body: some View {
    HStack(spacing: 6) {
      MhSymbol(name: symbol, groesse: 16)
      Text(text).lineLimit(1).minimumScaleFactor(0.8)
    }
  }
}

/// Die eine Hauptaktion einer Ansicht: Fläche in `primary`, Schrift in
/// `onPrimary`.
struct MhHauptaktion: ButtonStyle {
  @Environment(\.isEnabled) private var aktiv

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.mhLabel)
      .foregroundStyle(MhUhr.onPrimary)
      .frame(maxWidth: .infinity, minHeight: 48)
      .background(MhUhr.primary, in: Capsule())
      .opacity(aktiv ? (configuration.isPressed ? 0.8 : 1) : 0.45)
  }
}

/// Weitere Aktionen: neutrale Fläche, Text in Textfarbe.
struct MhNebenaktion: ButtonStyle {
  @Environment(\.isEnabled) private var aktiv

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.mhLabel)
      .foregroundStyle(MhUhr.text)
      .padding(.horizontal, 14)
      .frame(minHeight: 36)
      .background(configuration.isPressed ? MhUhr.surfaceSubtle : MhUhr.surface, in: Capsule())
      // Die Tippfläche ist größer als die sichtbare Form.
      .frame(minHeight: MhUhr.tippflaeche)
      .contentShape(Rectangle())
      .opacity(aktiv ? 1 : 0.45)
  }
}

/// Leise Aktionen und Löschen: nur Text, ohne Fläche.
struct MhTextaktion: ButtonStyle {
  let farbe: Color
  @Environment(\.isEnabled) private var aktiv

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.mhLabel)
      .foregroundStyle(farbe)
      .padding(.horizontal, 14)
      .frame(minHeight: MhUhr.tippflaeche)
      .contentShape(Rectangle())
      .opacity(aktiv ? (configuration.isPressed ? 0.6 : 1) : 0.45)
  }
}

/// Gruppenlabel in Versalien.
private struct Gruppenlabel: View {
  let text: String

  var body: some View {
    Text(text.uppercased())
      .font(.mhGruppe)
      .tracking(0.9)
      .foregroundStyle(MhUhr.textTertiary)
      .padding(.top, 4)
      .accessibilityLabel(text)
      .accessibilityAddTraits(.isHeader)
  }
}

/// Hinweis mit Symbol in Semantikfarbe und Text in Textfarbe.
private struct Hinweis: View {
  let text: String
  let symbol: String
  let farbe: Color

  var body: some View {
    VStack(spacing: 2) {
      MhSymbol(name: symbol, groesse: 18).foregroundStyle(farbe)
      Text(text)
        .font(.mhKlein)
        .foregroundStyle(MhUhr.text)
        .multilineTextAlignment(.center)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .combine)
  }
}

/// Fehlertext mit „Erneut versuchen“.
private struct Fehler: View {
  let text: String
  let laedt: Bool
  let onErneut: () -> Void

  var body: some View {
    VStack(spacing: 2) {
      MhSymbol(name: "MhAlert", groesse: 18).foregroundStyle(MhUhr.danger)
      Text(text)
        .font(.mhKlein)
        .foregroundStyle(MhUhr.text)
        .multilineTextAlignment(.center)
      Button("Erneut versuchen", action: onErneut)
        .buttonStyle(MhNebenaktion())
        .disabled(laedt)
    }
    .frame(maxWidth: .infinity)
  }
}
