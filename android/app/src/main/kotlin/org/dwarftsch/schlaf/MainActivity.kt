package org.dwarftsch.schlaf

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import org.dwarftsch.schlaf.uhr.UhrZentrale

class MainActivity : FlutterActivity() {

    // Solange die App läuft, beantwortet sie die Anfragen der Uhr selbst.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        UhrZentrale.appVerbinden(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        UhrZentrale.appTrennen()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
