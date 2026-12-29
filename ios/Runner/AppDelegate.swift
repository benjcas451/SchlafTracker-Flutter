import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Die Apple Watch fragt über das iPhone, auch wenn iOS die App dafür nur
    // im Hintergrund weckt.
    UhrZentrale.shared.starten()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Solange die App läuft, beantwortet sie die Anfragen der Uhr selbst.
    UhrZentrale.shared.appVerbinden(engineBridge.applicationRegistrar.messenger())
  }
}
