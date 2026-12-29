package org.dwarftsch.schlaf.uhr

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Reicht Anfragen der Uhr-App an den Dart-Teil der Handy-App weiter
 * (`lib/uhr/uhr_bruecke.dart`) und gibt dessen Antwort zurück.
 *
 * * **Die App läuft:** Die Anfrage geht an deren Motor. Was die Uhr tippt,
 *   erscheint damit sofort in der offenen App.
 * * **Die App läuft nicht:** Die Zentrale startet einen eigenen Motor ohne
 *   Oberfläche mit dem Einstieg `uhrMain` (`lib/main.dart`). Er beantwortet
 *   Anfragen mit denselben Einstellungen und endet, wenn eine Weile niemand
 *   mehr fragt oder die App selbst startet.
 *
 * Alles läuft auf dem Main-Thread.
 */
object UhrZentrale {

    /** Name des Kanals; steht genauso in `lib/uhr/uhr_kanal.dart`. */
    const val KANAL = "org.dwarftsch.schlaf/uhr"

    private const val METHODE_ANFRAGE = "anfrage"
    private const val METHODE_BEREIT = "bereit"
    private const val EINSTIEG = "uhrMain"

    /** So lange darf der Dart-Teil für eine Antwort brauchen (samt Start). */
    private const val WARTEZEIT_MS = 20_000L

    /** So lange bleibt der Motor ohne Oberfläche nach der letzten Anfrage. */
    private const val NACHLAUF_MS = 30_000L

    private val main = Handler(Looper.getMainLooper())

    /** Ein Dart-Teil, der Anfragen beantworten kann. */
    private class Anschluss(val kanal: MethodChannel, val motor: FlutterEngine? = null) {
        /** Der Dart-Teil hat gemeldet, dass er Anfragen entgegennimmt. */
        var bereit = false
    }

    private class Auftrag(val anfrage: String, fertig: (String) -> Unit) {
        private var fertig: ((String) -> Unit)? = fertig

        /** Die Anfrage liegt beim Dart-Teil. */
        var unterwegs = false

        /** Antwortet genau einmal; spätere Aufrufe verpuffen. */
        fun antworten(text: String): Boolean {
            val ziel = fertig ?: return false
            fertig = null
            ziel(text)
            return true
        }
    }

    /** Der Motor der laufenden App (MainActivity). */
    private var app: Anschluss? = null

    /** Der eigene Motor ohne Oberfläche. */
    private var hintergrund: Anschluss? = null

    /** Anfragen, die auf einen bereiten Dart-Teil warten. */
    private val wartend = ArrayDeque<Auftrag>()

    /** Anfragen, die beim Dart-Teil liegen. */
    private var unterwegs = 0

    private val aufraeumen = Runnable { hintergrundBeenden() }

    // --- Anschlüsse ------------------------------------------------------------

    /** Die App ist gestartet; Anfragen gehen ab jetzt an ihren Motor. */
    fun appVerbinden(messenger: BinaryMessenger) {
        app = anschliessen(Anschluss(MethodChannel(messenger, KANAL)))
        hintergrundBeenden()
    }

    /** Der Motor der App wird abgebaut. */
    fun appTrennen() {
        app?.kanal?.setMethodCallHandler(null)
        app = null
    }

    private fun anschliessen(anschluss: Anschluss): Anschluss {
        anschluss.kanal.setMethodCallHandler { aufruf, ergebnis ->
            if (aufruf.method == METHODE_BEREIT) {
                anschluss.bereit = true
                ergebnis.success(null)
                wartendeSenden()
            } else {
                ergebnis.notImplemented()
            }
        }
        return anschluss
    }

    private fun hintergrundStarten(context: Context): Anschluss {
        val motor = FlutterEngine(context.applicationContext)
        val anschluss = anschliessen(
            Anschluss(MethodChannel(motor.dartExecutor.binaryMessenger, KANAL), motor),
        )
        motor.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                EINSTIEG,
            ),
        )
        return anschluss
    }

    /** Beendet den Motor ohne Oberfläche, sobald nichts mehr bei ihm liegt. */
    private fun hintergrundBeenden() {
        main.removeCallbacks(aufraeumen)
        val alt = hintergrund ?: return
        if (unterwegs > 0 || (app == null && wartend.isNotEmpty())) {
            main.postDelayed(aufraeumen, NACHLAUF_MS)
            return
        }
        hintergrund = null
        alt.kanal.setMethodCallHandler(null)
        alt.motor?.destroy()
    }

    // --- Anfragen ----------------------------------------------------------------

    /**
     * Beantwortet eine Anfrage der Uhr (JSON-Text). [fertig] bekommt genau
     * einmal die Antwort, auf dem Main-Thread; scheitert der Weg zum
     * Dart-Teil, ist es eine Antwort mit `"ok": false`.
     */
    fun anfrage(context: Context, anfrage: String, fertig: (String) -> Unit) {
        main.post {
            val auftrag = Auftrag(anfrage, fertig)
            wartend.addLast(auftrag)
            main.postDelayed({
                if (auftrag.antworten(fehler("Die App auf dem Handy antwortet nicht."))) {
                    if (auftrag.unterwegs) erledigt() else wartend.remove(auftrag)
                }
            }, WARTEZEIT_MS)

            if (app == null && hintergrund == null) {
                try {
                    hintergrund = hintergrundStarten(context)
                } catch (_: Exception) {
                    wartend.remove(auftrag)
                    auftrag.antworten(fehler("Die App auf dem Handy ließ sich nicht starten."))
                    return@post
                }
            }
            wartendeSenden()
        }
    }

    private fun wartendeSenden() {
        // Die laufende App geht vor: Dort sieht man den Tipp sofort.
        val ziel = (app ?: hintergrund)?.takeIf { it.bereit } ?: return
        while (wartend.isNotEmpty()) senden(ziel, wartend.removeFirst())
    }

    private fun senden(ziel: Anschluss, auftrag: Auftrag) {
        auftrag.unterwegs = true
        unterwegs++
        main.removeCallbacks(aufraeumen)
        ziel.kanal.invokeMethod(
            METHODE_ANFRAGE,
            auftrag.anfrage,
            object : MethodChannel.Result {
                override fun success(result: Any?) = antworten(
                    result as? String ?: fehler("Die App auf dem Handy hat nicht geantwortet."),
                )

                override fun error(code: String, message: String?, details: Any?) =
                    antworten(fehler("Die App auf dem Handy konnte die Anfrage nicht ausführen."))

                override fun notImplemented() =
                    antworten(fehler("Die App auf dem Handy kennt die Uhr noch nicht."))

                // Hat die Wartezeit schon geantwortet, ist hier nichts mehr zu tun.
                private fun antworten(antwort: String) {
                    if (auftrag.antworten(antwort)) erledigt()
                }
            },
        )
    }

    /** Eine Anfrage beim Dart-Teil ist beantwortet oder aufgegeben. */
    private fun erledigt() {
        unterwegs--
        main.removeCallbacks(aufraeumen)
        if (hintergrund != null) main.postDelayed(aufraeumen, NACHLAUF_MS)
    }

    /** Antwort im Protokoll der Uhr, wenn der Dart-Teil nicht antworten kann. */
    private fun fehler(text: String): String =
        JSONObject().put("ok", false).put("error", text).toString()
}
