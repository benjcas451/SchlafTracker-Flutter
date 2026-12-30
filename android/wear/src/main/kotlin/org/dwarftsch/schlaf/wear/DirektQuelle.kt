package org.dwarftsch.schlaf.wear

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject

/** Was vom Server zurückkam. */
class HttpAntwort(
    val status: Int,
    val text: String,
    /** Ziel einer Weiterleitung (Kopfzeile `Location`) oder leer. */
    val ziel: String = "",
    /** Die Antwort trägt die Kopfzeile `cf-ray`: Sie kam über Cloudflare. */
    val ueberCloudflare: Boolean = false,
)

/**
 * Eine Anfrage an die Schnittstelle. Wirft [NichtErreicht], wenn schon der
 * Verbindungsaufbau scheitert, und [QuelleFehler], wenn die Verbindung
 * danach abreißt (dann ist offen, ob die Anfrage ankam).
 */
fun interface Http {
    fun senden(methode: String, adresse: String, koerper: String?): HttpAntwort
}

/**
 * Der direkte Weg: Die Uhr spricht die `api.php` selbst an, mit der Adresse
 * und der Anmeldung, die sie vom Handy übernommen hat. Aufrufe und Regeln wie
 * in der Handy-App (`lib/services/api_service.dart`, `lib/state/app_state.dart`).
 */
class DirektQuelle(
    private val adresse: String,
    private val http: Http,
) : SchlafQuelle {

    constructor(verbindung: ServerVerbindung) : this(verbindung.adresse, UrlHttp(verbindung))

    override fun stand(): Antwort = Antwort(status())

    override fun start(): Antwort = tippen {
        val schlaf = schreiben("start", null)
        Antwort(status(), Rueckgaengig(Rueckgaengig.Art.START, schlaf.id))
    }

    override fun stop(): Antwort = tippen {
        val schlaf = schreiben("stop", null)
        Antwort(
            status(),
            Rueckgaengig(Rueckgaengig.Art.STOP, schlaf.id, schlaf.ende),
            meldung = "Aufgewacht nach ${Texte.dauer(schlaf.dauerMinuten)}",
        )
    }

    override fun unterbrechung(grund: Grund, schritt: Int): Antwort = tippen {
        schreiben(
            "unterbrechung",
            JSONObject().put("grund", grund.schluessel).put("schritt", schritt),
        )
        Antwort(status())
    }

    override fun zuruecknehmen(tipp: Rueckgaengig): Antwort = tippen {
        when (tipp.art) {
            // Nach „Schläft jetzt“: der eben begonnene Eintrag verschwindet.
            Rueckgaengig.Art.START -> {
                anfrage("POST", "delete", JSONObject().put("id", tipp.id))
                Antwort(status(), meldung = "Zurückgenommen")
            }
            // Nach „Aufgewacht“: `ende: null` öffnet den Eintrag wieder.
            Rueckgaengig.Art.STOP -> {
                schreiben("update", JSONObject().put("id", tipp.id).put("ende", JSONObject.NULL))
                Antwort(status(), meldung = "Schläft weiter")
            }
        }
    }

    // --- Aufrufe ---------------------------------------------------------------

    /**
     * Ein 409 heißt meist, dass ein anderes Gerät schon getippt hat: Dann
     * kommt der neu geladene Stand mit einem Hinweis statt eines Fehlers.
     */
    private fun tippen(tun: () -> Antwort): Antwort = try {
        tun()
    } catch (konflikt: Konflikt) {
        Antwort(status(), meldung = "${konflikt.message} Der Stand wurde neu geladen.")
    }

    private fun status(): Stand = Stand.ausJson(anfrage("GET", "status", null))

    private fun schreiben(aktion: String, koerper: JSONObject?): Schlaf =
        Schlaf.ausJson(anfrage("POST", aktion, koerper).optJSONObject("eintrag"))
            ?: throw QuelleFehler("Die Antwort des Servers ist nicht lesbar.")

    private fun anfrage(methode: String, aktion: String, koerper: JSONObject?): JSONObject {
        val trenner = if (adresse.contains('?')) '&' else '?'
        val antwort = http.senden(methode, "$adresse${trenner}action=$aktion", koerper?.toString())
        return auswerten(antwort)
    }

    private fun auswerten(antwort: HttpAntwort): JSONObject {
        val status = antwort.status
        // Cloudflare Access fängt die Anfrage am Rand ab; der Server hat sie
        // dann nie gesehen und der Weg über das Handy ist gefahrlos.
        if (status in 300..399) {
            if (antwort.ziel.contains(ACCESS_ANMELDUNG)) {
                throw NichtErreicht("Cloudflare Access hat die Uhr abgewiesen.")
            }
            throw QuelleFehler("Der Server leitet weiter ($status).")
        }
        val json = runCatching { JSONObject(antwort.text) }.getOrNull()
        val vomServer = json?.optString("error")?.trim()?.ifEmpty { null }
        if (status == 403 && antwort.ueberCloudflare && vomServer == null) {
            throw NichtErreicht("Cloudflare Access hat den Zugriff abgelehnt.")
        }
        if (status == 401 || status == 403) {
            throw QuelleFehler(
                "Die Anmeldung wurde abgelehnt ($status). Bitte die Verbindung am Handy " +
                    "prüfen und auf der Uhr neu übernehmen.",
            )
        }
        if (status == 409) throw Konflikt(vomServer ?: "Der Stand hat sich geändert.")
        if (status >= 400) {
            throw QuelleFehler(vomServer ?: "Der Server meldet einen Fehler ($status).")
        }
        return json ?: throw QuelleFehler("Die Antwort des Servers war kein JSON.")
    }

    /** 409: läuft schon einer, läuft keiner, nicht mehr der neueste. */
    private class Konflikt(message: String) : Exception(message)

    private companion object {
        const val ACCESS_ANMELDUNG = "cloudflareaccess.com"
    }
}

/** [Http] über [HttpURLConnection], mit der Anmeldung der [verbindung]. */
class UrlHttp(private val verbindung: ServerVerbindung) : Http {

    private val socketFactory by lazy {
        val zertifikat = verbindung.zertifikatPem
        val schluessel = verbindung.schluesselPem
        if (zertifikat == null || schluessel == null) {
            null
        } else {
            ClientZertifikat.socketFactory(zertifikat, schluessel)
        }
    }

    override fun senden(methode: String, adresse: String, koerper: String?): HttpAntwort {
        // Bis zum Ende von connect() hat der Server nichts gesehen.
        val strecke = try {
            val strecke = URL(adresse).openConnection() as HttpURLConnection
            if (strecke is HttpsURLConnection) socketFactory?.let { strecke.sslSocketFactory = it }
            strecke.requestMethod = methode
            strecke.connectTimeout = WARTEZEIT_MS
            strecke.readTimeout = WARTEZEIT_MS
            // Weiterleitungen selbst auswerten: Sonst landet die Anmeldeseite
            // von Cloudflare Access als HTML im JSON-Leser.
            strecke.instanceFollowRedirects = false
            strecke.setRequestProperty("Accept", "application/json")
            verbindung.apiKey?.let { strecke.setRequestProperty("X-API-Key", it) }
            val cfId = verbindung.cfClientId
            val cfSecret = verbindung.cfClientSecret
            if (cfId != null && cfSecret != null) {
                strecke.setRequestProperty("CF-Access-Client-Id", cfId)
                strecke.setRequestProperty("CF-Access-Client-Secret", cfSecret)
            }
            if (koerper != null) {
                strecke.doOutput = true
                strecke.setRequestProperty("Content-Type", "application/json")
            }
            strecke.connect()
            strecke
        } catch (fehler: ZertifikatFehler) {
            throw NichtErreicht(fehler.message ?: "Das Client-Zertifikat ist unbrauchbar.")
        } catch (_: Exception) {
            throw NichtErreicht("Der Server ist von der Uhr aus nicht erreichbar.")
        }

        // Ab hier ist die Anfrage unterwegs.
        try {
            if (koerper != null) {
                strecke.outputStream.use { it.write(koerper.toByteArray(Charsets.UTF_8)) }
            }
            val status = strecke.responseCode
            val strom = if (status in 200..299) strecke.inputStream else strecke.errorStream
            return HttpAntwort(
                status = status,
                text = strom?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty(),
                ziel = strecke.getHeaderField("Location").orEmpty(),
                ueberCloudflare = strecke.getHeaderField("cf-ray") != null,
            )
        } catch (_: IOException) {
            val unklar = if (methode == "GET") "" else " Ob der Tipp angekommen ist, ist unklar."
            throw QuelleFehler("Die Verbindung zum Server wurde unterbrochen.$unklar")
        } finally {
            strecke.disconnect()
        }
    }

    private companion object {
        const val WARTEZEIT_MS = 15_000
    }
}
