import Flutter
import UIKit
import WatchConnectivity

/// Reicht Anfragen der Apple Watch an den Dart-Teil der App weiter
/// (`lib/uhr/uhr_bruecke.dart`) und gibt dessen Antwort zurück.
///
/// * **Die App läuft:** Die Anfrage geht an deren Motor. Was die Uhr tippt,
///   erscheint damit sofort in der offenen App.
/// * **Die App läuft nicht:** iOS weckt sie für die Uhr im Hintergrund, ohne
///   Oberfläche. Die Zentrale startet dann einen eigenen Motor mit dem
///   Einstieg `uhrMain` (`lib/main.dart`). Er beantwortet Anfragen mit
///   denselben Einstellungen und endet, wenn eine Weile niemand mehr fragt
///   oder die App selbst startet.
///
/// Anfrage und Antwort reisen als JSON-Text (`anfrage`, `antwort`), weil
/// WatchConnectivity kein `null` in Wörterbüchern überträgt. Alles außer dem
/// Empfang läuft auf dem Main-Thread.
final class UhrZentrale: NSObject {

  static let shared = UhrZentrale()

  /// Name des Kanals; steht genauso in `lib/uhr/uhr_kanal.dart`.
  static let kanalName = "org.dwarftsch.schlaf/uhr"

  private static let methodeAnfrage = "anfrage"
  private static let methodeBereit = "bereit"
  private static let einstieg = "uhrMain"

  /// So lange darf der Dart-Teil für eine Antwort brauchen (samt Start).
  private static let wartezeit: TimeInterval = 20

  /// So lange bleibt der Motor ohne Oberfläche nach der letzten Anfrage.
  private static let nachlauf: TimeInterval = 30

  /// Ein Dart-Teil, der Anfragen beantworten kann.
  private final class Anschluss {
    let kanal: FlutterMethodChannel
    let motor: FlutterEngine?
    /// Der Dart-Teil hat gemeldet, dass er Anfragen entgegennimmt.
    var bereit = false

    init(kanal: FlutterMethodChannel, motor: FlutterEngine? = nil) {
      self.kanal = kanal
      self.motor = motor
    }
  }

  private final class Auftrag {
    let anfrage: String
    /// Die Anfrage liegt beim Dart-Teil.
    var unterwegs = false
    private var fertig: ((String) -> Void)?

    init(anfrage: String, fertig: @escaping (String) -> Void) {
      self.anfrage = anfrage
      self.fertig = fertig
    }

    /// Antwortet genau einmal; spätere Aufrufe verpuffen.
    func antworten(_ text: String) -> Bool {
      guard let ziel = fertig else { return false }
      fertig = nil
      ziel(text)
      return true
    }
  }

  /// Der Motor der laufenden App.
  private var app: Anschluss?

  /// Der eigene Motor ohne Oberfläche.
  private var hintergrund: Anschluss?

  /// Anfragen, die auf einen bereiten Dart-Teil warten.
  private var wartend: [Auftrag] = []

  /// Anfragen, die beim Dart-Teil liegen.
  private var unterwegs = 0

  private var aufraeumen: DispatchWorkItem?

  // MARK: - Start

  /// Beim Start der App: ab jetzt Nachrichten der Uhr annehmen.
  func starten() {
    guard WCSession.isSupported() else { return }
    WCSession.default.delegate = self
    WCSession.default.activate()
  }

  // MARK: - Anschlüsse

  /// Die App ist mit Oberfläche gestartet; Anfragen gehen ab jetzt an ihren Motor.
  func appVerbinden(_ messenger: FlutterBinaryMessenger) {
    app = anschliessen(
      Anschluss(kanal: FlutterMethodChannel(name: Self.kanalName, binaryMessenger: messenger)))
    hintergrundBeenden()
  }

  private func anschliessen(_ anschluss: Anschluss) -> Anschluss {
    anschluss.kanal.setMethodCallHandler { [weak self, weak anschluss] aufruf, ergebnis in
      guard aufruf.method == Self.methodeBereit else {
        ergebnis(FlutterMethodNotImplemented)
        return
      }
      anschluss?.bereit = true
      ergebnis(nil)
      self?.wartendeSenden()
    }
    return anschluss
  }

  private func hintergrundStarten() -> Anschluss {
    let motor = FlutterEngine(name: "uhr", project: nil, allowHeadlessExecution: true)
    // Erst starten, dann den Kanal anlegen: Vor dem Start nimmt der Motor
    // keinen Empfänger für Nachrichten an.
    motor.run(withEntrypoint: Self.einstieg)
    let anschluss = anschliessen(
      Anschluss(
        kanal: FlutterMethodChannel(
          name: Self.kanalName, binaryMessenger: motor.binaryMessenger),
        motor: motor))
    // Die Plugins (Einstellungen, Schlüsselbund, Datenbank) braucht auch
    // dieser Motor. Der Dart-Teil meldet sich und fragt nach ihnen erst,
    // wenn der Main-Thread wieder frei ist; bis dahin steht alles bereit.
    GeneratedPluginRegistrant.register(with: motor)
    return anschluss
  }

  /// Beendet den Motor ohne Oberfläche, sobald nichts mehr bei ihm liegt.
  private func hintergrundBeenden() {
    aufraeumen?.cancel()
    aufraeumen = nil
    guard let alt = hintergrund else { return }
    if unterwegs > 0 || (app == nil && !wartend.isEmpty) {
      spaeterAufraeumen()
      return
    }
    hintergrund = nil
    alt.kanal.setMethodCallHandler(nil)
    alt.motor?.destroyContext()
  }

  private func spaeterAufraeumen() {
    aufraeumen?.cancel()
    let arbeit = DispatchWorkItem { [weak self] in self?.hintergrundBeenden() }
    aufraeumen = arbeit
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.nachlauf, execute: arbeit)
  }

  // MARK: - Anfragen

  /// Beantwortet eine Anfrage der Uhr (JSON-Text). `fertig` bekommt genau
  /// einmal die Antwort, auf dem Main-Thread; scheitert der Weg zum
  /// Dart-Teil, ist es eine Antwort mit `"ok": false`.
  func anfrage(_ anfrage: String, fertig: @escaping (String) -> Void) {
    DispatchQueue.main.async {
      let auftrag = Auftrag(anfrage: anfrage, fertig: fertig)
      self.wartend.append(auftrag)
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.wartezeit) {
        guard auftrag.antworten(Self.fehler("Die App auf dem iPhone antwortet nicht.")) else {
          return
        }
        if auftrag.unterwegs {
          self.erledigt()
        } else {
          self.wartend.removeAll { $0 === auftrag }
        }
      }
      if self.app == nil, self.hintergrund == nil {
        self.hintergrund = self.hintergrundStarten()
      }
      self.wartendeSenden()
    }
  }

  private func wartendeSenden() {
    // Die laufende App geht vor: Dort sieht man den Tipp sofort.
    guard let ziel = app ?? hintergrund, ziel.bereit else { return }
    let auftraege = wartend
    wartend = []
    auftraege.forEach { senden(ziel, $0) }
  }

  private func senden(_ ziel: Anschluss, _ auftrag: Auftrag) {
    auftrag.unterwegs = true
    unterwegs += 1
    aufraeumen?.cancel()
    ziel.kanal.invokeMethod(Self.methodeAnfrage, arguments: auftrag.anfrage) { ergebnis in
      let antwort =
        ergebnis as? String
        ?? Self.fehler("Die App auf dem iPhone konnte die Anfrage nicht ausführen.")
      // Hat die Wartezeit schon geantwortet, ist hier nichts mehr zu tun.
      if auftrag.antworten(antwort) { self.erledigt() }
    }
  }

  /// Eine Anfrage beim Dart-Teil ist beantwortet oder aufgegeben.
  private func erledigt() {
    unterwegs -= 1
    if hintergrund != nil { spaeterAufraeumen() }
  }

  /// Antwort im Protokoll der Uhr, wenn der Dart-Teil nicht antworten kann.
  private static func fehler(_ text: String) -> String {
    let daten = try? JSONSerialization.data(withJSONObject: ["ok": false, "error": text])
    return daten.flatMap { String(data: $0, encoding: .utf8) } ?? #"{"ok": false}"#
  }
}

extension UhrZentrale: WCSessionDelegate {

  func session(
    _ session: WCSession,
    didReceiveMessage message: [String: Any],
    replyHandler: @escaping ([String: Any]) -> Void
  ) {
    anfrage(message["anfrage"] as? String ?? "") { antwort in
      replyHandler(["antwort": antwort])
    }
  }

  func session(
    _ session: WCSession,
    activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {}

  func sessionDidBecomeInactive(_ session: WCSession) {}

  /// Nach dem Wechsel auf eine andere Uhr die Verbindung neu aufbauen.
  func sessionDidDeactivate(_ session: WCSession) {
    session.activate()
  }
}
