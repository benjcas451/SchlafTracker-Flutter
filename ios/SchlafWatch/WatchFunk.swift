import Foundation
import WatchConnectivity

/// `HandyFunk` über WatchConnectivity: schickt die Anfrage mit
/// `WCSession.sendMessage` an die iPhone-App. Dort nimmt `UhrZentrale` sie
/// entgegen; läuft die App nicht, weckt iOS sie dafür im Hintergrund.
///
/// Anfrage und Antwort reisen als JSON-Text (`anfrage`, `antwort`), weil
/// WatchConnectivity kein `null` in Wörterbüchern überträgt.
final class WatchFunk: NSObject, HandyFunk, WCSessionDelegate {

  static let nichtErreichbar =
    "Das iPhone ist nicht erreichbar. Bitte in die Nähe holen und Bluetooth prüfen."

  static let keineAntwort = "Das iPhone hat nicht geantwortet. Bitte noch einmal versuchen."

  private let session: WCSession? = WCSession.isSupported() ? .default : nil

  override init() {
    super.init()
    session?.delegate = self
    session?.activate()
  }

  func senden(_ anfrage: Data) async throws -> Data {
    guard let session, let text = String(data: anfrage, encoding: .utf8) else {
      throw NichtErreicht(Self.nichtErreichbar)
    }
    // Direkt nach dem Start ist die Verbindung oft noch im Aufbau.
    var versuche = 0
    while session.activationState != .activated || !session.isReachable {
      if session.activationState == .notActivated { session.activate() }
      versuche += 1
      if versuche > 20 { throw NichtErreicht(Self.nichtErreichbar) }
      try? await Task.sleep(nanoseconds: 150_000_000)
    }

    return try await withCheckedThrowingContinuation { fortsetzung in
      session.sendMessage(
        ["anfrage": text],
        replyHandler: { antwort in
          if let text = antwort["antwort"] as? String, let daten = text.data(using: .utf8) {
            fortsetzung.resume(returning: daten)
          } else {
            fortsetzung.resume(
              throwing: QuelleFehler("Die Antwort der iPhone-App ist nicht lesbar."))
          }
        },
        errorHandler: { fehler in
          fortsetzung.resume(throwing: Self.einordnen(fehler))
        })
    }
  }

  /// Nur wenn die Nachricht das iPhone nachweislich nicht erreicht hat, darf
  /// die Uhr es als „nichts geschrieben“ werten.
  private static func einordnen(_ fehler: Error) -> Error {
    guard let fehler = fehler as? WCError else { return QuelleFehler(keineAntwort) }
    switch fehler.code {
    case .notReachable, .sessionNotActivated, .deviceNotPaired, .companionAppNotInstalled,
      .sessionNotSupported, .sessionInactive:
      return NichtErreicht(nichtErreichbar)
    default:
      return QuelleFehler(keineAntwort)
    }
  }

  // MARK: - WCSessionDelegate

  func session(
    _ session: WCSession,
    activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {}
}
