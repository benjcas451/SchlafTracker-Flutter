package org.dwarftsch.schlaf.wear

import android.content.Context
import java.util.Base64
import org.json.JSONObject

/**
 * Die vom Handy übernommene Verbindung zum Server. Solange keine hinterlegt
 * ist, läuft alles über das Handy.
 */
data class ServerVerbindung(
    /** Vollständige Adresse der `api.php`, wie auf dem Handy eingetragen. */
    val adresse: String,
    /** Kopfzeile `X-API-Key`; bei mTLS und Cloudflare freiwillig. */
    val apiKey: String?,
    /** `client.crt` als PEM; nur bei mTLS. */
    val zertifikatPem: ByteArray? = null,
    /** `client.key` als PEM; nur bei mTLS. */
    val schluesselPem: ByteArray? = null,
    /** Client-ID von Cloudflare Access; nur bei dieser Anmeldung. */
    val cfClientId: String? = null,
    /** Client-Secret von Cloudflare Access. */
    val cfClientSecret: String? = null,
) {
    val istMtls: Boolean get() = zertifikatPem != null && schluesselPem != null

    val istCloudflare: Boolean get() = cfClientId != null && cfClientSecret != null

    /** Kurzbeschreibung für die Statuszeile der Uhr. */
    val beschreibung: String
        get() = when {
            istCloudflare && apiKey != null -> "Direkt · Cloudflare + Key"
            istCloudflare -> "Direkt · Cloudflare"
            istMtls && apiKey != null -> "Direkt · mTLS + Key"
            istMtls -> "Direkt · mTLS"
            else -> "Direkt · API-Key"
        }

    // Schlüsselmaterial bleibt aus equals und hashCode heraus: Die Adresse
    // und die Art der Anmeldung kennzeichnen die Verbindung ausreichend.
    override fun equals(other: Any?): Boolean =
        other is ServerVerbindung && other.adresse == adresse && other.apiKey == apiKey &&
            other.istMtls == istMtls && other.cfClientId == cfClientId &&
            other.cfClientSecret == cfClientSecret

    override fun hashCode(): Int = adresse.hashCode()

    override fun toString(): String = "ServerVerbindung($beschreibung)"

    companion object {
        /**
         * Baut die Verbindung aus der Antwort des Handys auf `verbindung`.
         * Liefert `null`, wenn es nichts zu übernehmen gibt (Betriebsart
         * „Lokal“) oder die Uhr die Anmeldung nicht kennt.
         */
        fun ausAntwort(daten: JSONObject): ServerVerbindung? {
            val adresse = daten.optString("base_url").trim()
            if (!adresse.startsWith("https://")) return null
            val key = daten.optString("api_key").trim().ifEmpty { null }
            return when (daten.optString("mode")) {
                "apiKey" -> key?.let { ServerVerbindung(adresse, it) }

                "api" -> {
                    val zertifikat = ausBase64(daten.optString("client_cert")) ?: return null
                    val schluessel = ausBase64(daten.optString("client_key")) ?: return null
                    ServerVerbindung(adresse, key, zertifikat, schluessel)
                }

                "cloudflare" -> {
                    // Ein halbes Token ist so gut wie keines.
                    val id = daten.optString("cf_access_client_id").trim().ifEmpty { null }
                    val secret = daten.optString("cf_access_client_secret").trim().ifEmpty { null }
                    if (id == null || secret == null) return null
                    ServerVerbindung(adresse, key, cfClientId = id, cfClientSecret = secret)
                }

                else -> null
            }
        }

        private fun ausBase64(text: String): ByteArray? {
            if (text.isBlank()) return null
            return runCatching { Base64.getDecoder().decode(text.trim()) }.getOrNull()
        }
    }
}

/**
 * Legt die übernommene Verbindung im privaten Speicher der Uhr-App ab. Sie
 * ist damit vor anderen Apps geschützt, nicht aber auf einer entsperrten,
 * gerooteten Uhr.
 */
class VerbindungSpeicher(context: Context) {

    private val prefs =
        context.applicationContext.getSharedPreferences(DATEI, Context.MODE_PRIVATE)

    fun laden(): ServerVerbindung? {
        val adresse = prefs.getString(ADRESSE, null)?.ifEmpty { null } ?: return null
        val verbindung = ServerVerbindung(
            adresse = adresse,
            apiKey = prefs.getString(API_KEY, null)?.ifEmpty { null },
            zertifikatPem = prefs.getString(ZERTIFIKAT, null).alsBytes(),
            schluesselPem = prefs.getString(SCHLUESSEL, null).alsBytes(),
            cfClientId = prefs.getString(CF_CLIENT_ID, null)?.ifEmpty { null },
            cfClientSecret = prefs.getString(CF_CLIENT_SECRET, null)?.ifEmpty { null },
        )
        val brauchbar = verbindung.apiKey != null || verbindung.istMtls || verbindung.istCloudflare
        return if (brauchbar) verbindung else null
    }

    fun speichern(verbindung: ServerVerbindung) {
        prefs.edit()
            .putString(ADRESSE, verbindung.adresse)
            .putString(API_KEY, verbindung.apiKey)
            .putString(ZERTIFIKAT, verbindung.zertifikatPem.alsText())
            .putString(SCHLUESSEL, verbindung.schluesselPem.alsText())
            .putString(CF_CLIENT_ID, verbindung.cfClientId)
            .putString(CF_CLIENT_SECRET, verbindung.cfClientSecret)
            .apply()
    }

    fun loeschen() {
        prefs.edit().clear().apply()
    }

    private fun String?.alsBytes(): ByteArray? {
        if (isNullOrEmpty()) return null
        return runCatching { Base64.getDecoder().decode(this) }.getOrNull()
    }

    private fun ByteArray?.alsText(): String? = this?.let { Base64.getEncoder().encodeToString(it) }

    private companion object {
        const val DATEI = "schlaf_wear_verbindung"
        const val ADRESSE = "adresse"
        const val API_KEY = "api_key"
        const val ZERTIFIKAT = "client_cert"
        const val SCHLUESSEL = "client_key"
        const val CF_CLIENT_ID = "cf_access_client_id"
        const val CF_CLIENT_SECRET = "cf_access_client_secret"
    }
}
