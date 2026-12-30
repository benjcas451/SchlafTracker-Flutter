package org.dwarftsch.schlaf.wear

import java.util.Base64
import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ServerVerbindungTest {

    private val adresse = "https://example.org/schlaf-tracker/api.php"

    private fun antwort(vararg felder: Pair<String, String>): JSONObject =
        JSONObject().apply { felder.forEach { (name, wert) -> put(name, wert) } }

    @Test
    fun `Betriebsart Lokal - nichts zu übernehmen`() {
        assertNull(ServerVerbindung.ausAntwort(antwort("mode" to "lokal")))
    }

    @Test
    fun `API-Key`() {
        val verbindung = ServerVerbindung.ausAntwort(
            antwort("mode" to "apiKey", "base_url" to adresse, "api_key" to "erfunden"),
        )!!
        assertEquals(adresse, verbindung.adresse)
        assertEquals("erfunden", verbindung.apiKey)
        assertEquals("Direkt · API-Key", verbindung.beschreibung)
        // Ohne Schlüssel gibt es bei dieser Anmeldung keine Verbindung.
        assertNull(
            ServerVerbindung.ausAntwort(antwort("mode" to "apiKey", "base_url" to adresse, "api_key" to "")),
        )
    }

    @Test
    fun `mTLS mit Zertifikat und Schlüssel als Base64, der Key ist freiwillig`() {
        val pem = "-----BEGIN CERTIFICATE-----\nZXJmdW5kZW4=\n-----END CERTIFICATE-----\n".toByteArray()
        val base64 = Base64.getEncoder().encodeToString(pem)
        val verbindung = ServerVerbindung.ausAntwort(
            antwort(
                "mode" to "api", "base_url" to adresse, "api_key" to "",
                "client_cert" to base64, "client_key" to base64,
            ),
        )!!
        assertTrue(verbindung.istMtls)
        assertNull(verbindung.apiKey)
        assertArrayEquals(pem, verbindung.zertifikatPem)
        assertEquals("Direkt · mTLS", verbindung.beschreibung)
        assertEquals("Direkt · mTLS + Key", verbindung.copy(apiKey = "erfunden").beschreibung)
        // Fehlt eine der beiden Dateien, bleibt es beim Weg über das Handy.
        assertNull(
            ServerVerbindung.ausAntwort(
                antwort("mode" to "api", "base_url" to adresse, "client_cert" to base64),
            ),
        )
    }

    @Test
    fun `Cloudflare Access braucht beide Kopfzeilen`() {
        val verbindung = ServerVerbindung.ausAntwort(
            antwort(
                "mode" to "cloudflare", "base_url" to adresse, "api_key" to "erfunden",
                "cf_access_client_id" to "erfunden.access", "cf_access_client_secret" to "geheim",
            ),
        )!!
        assertTrue(verbindung.istCloudflare)
        assertEquals("Direkt · Cloudflare + Key", verbindung.beschreibung)
        assertNull(
            ServerVerbindung.ausAntwort(
                antwort("mode" to "cloudflare", "base_url" to adresse, "cf_access_client_id" to "nur-id"),
            ),
        )
    }

    @Test
    fun `nur https und nur bekannte Anmeldungen`() {
        assertNull(
            ServerVerbindung.ausAntwort(
                antwort("mode" to "apiKey", "base_url" to "http://example.org/api.php", "api_key" to "x"),
            ),
        )
        assertNull(
            ServerVerbindung.ausAntwort(
                antwort("mode" to "passkey", "base_url" to adresse, "api_key" to "x"),
            ),
        )
    }

    @Test
    fun `Schlüssel stehen nicht im Text der Verbindung`() {
        val verbindung = ServerVerbindung(adresse, "sehr-geheim")
        assertEquals("ServerVerbindung(Direkt · API-Key)", verbindung.toString())
    }
}
