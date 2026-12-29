package org.dwarftsch.schlaf.uhr

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Nur im Debug-Build: stellt eine Anfrage der Uhr nach, ohne Uhr. So lässt
 * sich im Emulator prüfen, dass die Handy-App auch dann antwortet, wenn sie
 * nicht läuft (`tool/uhr_probe.sh`).
 *
 *     adb shell am broadcast -n org.dwarftsch.schlaf/.uhr.UhrProbe \
 *         --es anfrage '{"action":"status"}' --es kennung 1
 *
 * Die Antwort steht danach im Protokoll: `adb logcat -d -s UhrProbe`.
 */
class UhrProbe : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val anfrage = intent.getStringExtra("anfrage") ?: return
        val kennung = intent.getStringExtra("kennung").orEmpty()
        // Der Prozess bleibt am Leben, bis die Antwort da ist.
        val wartend = goAsync()
        UhrZentrale.anfrage(context.applicationContext, anfrage) { antwort ->
            Log.i(MARKE, "$kennung $antwort")
            wartend.finish()
        }
    }

    private companion object {
        const val MARKE = "UhrProbe"
    }
}
