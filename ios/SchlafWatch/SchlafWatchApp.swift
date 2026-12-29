import SwiftUI

@main
struct SchlafWatchApp: App {
  @StateObject private var modell = UhrModell(beispiel: Bildschirmfoto.quelle)

  var body: some Scene {
    WindowGroup {
      ContentView(start: Bildschirmfoto.ansicht)
        .environmentObject(modell)
    }
  }
}
