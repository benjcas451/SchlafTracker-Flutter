package org.dwarftsch.schlaf.wear

import java.io.ByteArrayInputStream
import java.security.KeyFactory
import java.security.KeyStore
import java.security.PrivateKey
import java.security.cert.Certificate
import java.security.cert.CertificateFactory
import java.security.spec.PKCS8EncodedKeySpec
import java.util.Base64
import javax.net.ssl.KeyManagerFactory
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocketFactory

/** Das Client-Zertifikat lässt sich auf der Uhr nicht verwenden. */
class ZertifikatFehler(message: String) : Exception(message)

/**
 * Baut aus den vom Handy übernommenen PEM-Dateien (`client.crt`,
 * `client.key`) eine [SSLSocketFactory], die das Client-Zertifikat beim
 * Verbindungsaufbau vorzeigt (Anmeldung mTLS).
 *
 * Der Schlüssel muss ohne Passwort vorliegen, als PKCS#8
 * (`BEGIN PRIVATE KEY`, RSA oder EC) oder PKCS#1 (`BEGIN RSA PRIVATE KEY`).
 */
object ClientZertifikat {

    fun socketFactory(zertifikatPem: ByteArray, schluesselPem: ByteArray): SSLSocketFactory {
        val kette = zertifikatskette(zertifikatPem)
        val schluessel = privaterSchluessel(schluesselPem)

        val ablage = KeyStore.getInstance("PKCS12")
        ablage.load(null, null)
        ablage.setKeyEntry(ALIAS, schluessel, PASSWORT, kette)

        val verwalter = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm())
        verwalter.init(ablage, PASSWORT)

        // Ohne eigene Vertrauensanker: Das Zertifikat des Servers wird weiter
        // gegen die des Systems geprüft.
        val kontext = SSLContext.getInstance("TLS")
        kontext.init(verwalter.keyManagers, null, null)
        return kontext.socketFactory
    }

    private fun zertifikatskette(pem: ByteArray): Array<Certificate> {
        val zertifikate = runCatching {
            CertificateFactory.getInstance("X.509").generateCertificates(ByteArrayInputStream(pem))
        }.getOrNull()
        if (zertifikate.isNullOrEmpty()) {
            throw ZertifikatFehler("client.crt enthält kein Zertifikat im PEM-Format.")
        }
        return zertifikate.toTypedArray()
    }

    private fun privaterSchluessel(pem: ByteArray): PrivateKey {
        val block = pemBlock(String(pem, Charsets.ISO_8859_1))
            ?: throw ZertifikatFehler("client.key enthält keinen Schlüssel im PEM-Format.")
        if (block.art.contains("ENCRYPTED")) {
            throw ZertifikatFehler(
                "client.key ist mit einem Passwort geschützt. Bitte am Handy eine Datei " +
                    "ohne Passwort hinterlegen.",
            )
        }
        val der = when (block.art) {
            "PRIVATE KEY" -> block.inhalt
            "RSA PRIVATE KEY" -> pkcs1AlsPkcs8(block.inhalt)
            else -> throw ZertifikatFehler(
                "Die Uhr kann diesen Schlüssel nicht lesen (${block.art}). Bitte einmal " +
                    "umwandeln: openssl pkcs8 -topk8 -nocrypt -in client.key -out client.key",
            )
        }
        val angabe = PKCS8EncodedKeySpec(der)
        for (verfahren in listOf("RSA", "EC")) {
            runCatching { KeyFactory.getInstance(verfahren).generatePrivate(angabe) }
                .getOrNull()
                ?.let { return it }
        }
        throw ZertifikatFehler("client.key lässt sich nicht lesen.")
    }

    private class PemBlock(val art: String, val inhalt: ByteArray)

    /** Der erste Block `-----BEGIN <art>-----` einer PEM-Datei. */
    private fun pemBlock(text: String): PemBlock? {
        val anfang = Regex("-----BEGIN ([A-Z0-9 ]+)-----").find(text) ?: return null
        val ende = text.indexOf("-----END", anfang.range.last)
        if (ende < 0) return null
        val inhalt = runCatching {
            Base64.getMimeDecoder().decode(text.substring(anfang.range.last + 1, ende).trim())
        }.getOrNull() ?: return null
        return PemBlock(anfang.groupValues[1].trim(), inhalt)
    }

    /**
     * Verpackt einen RSA-Schlüssel im Format PKCS#1 als PKCS#8, weil
     * [PKCS8EncodedKeySpec] nur das versteht:
     *
     *     SEQUENCE { INTEGER 0, AlgorithmIdentifier(rsaEncryption), OCTET STRING }
     */
    private fun pkcs1AlsPkcs8(pkcs1: ByteArray): ByteArray {
        val version = byteArrayOf(0x02, 0x01, 0x00)
        // SEQUENCE { OID 1.2.840.113549.1.1.1 (rsaEncryption), NULL }
        val verfahren = byteArrayOf(
            0x30, 0x0D, 0x06, 0x09, 0x2A, 0x86.toByte(), 0x48, 0x86.toByte(),
            0xF7.toByte(), 0x0D, 0x01, 0x01, 0x01, 0x05, 0x00,
        )
        val schluessel = byteArrayOf(0x04) + derLaenge(pkcs1.size) + pkcs1
        val inhalt = version + verfahren + schluessel
        return byteArrayOf(0x30) + derLaenge(inhalt.size) + inhalt
    }

    /** Längenfeld in DER: kurze Form bis 127, sonst lange Form. */
    private fun derLaenge(laenge: Int): ByteArray = when {
        laenge < 0x80 -> byteArrayOf(laenge.toByte())
        laenge <= 0xFF -> byteArrayOf(0x81.toByte(), laenge.toByte())
        laenge <= 0xFFFF -> byteArrayOf(0x82.toByte(), (laenge shr 8).toByte(), laenge.toByte())
        else -> byteArrayOf(
            0x83.toByte(),
            (laenge shr 16).toByte(),
            (laenge shr 8).toByte(),
            laenge.toByte(),
        )
    }

    private const val ALIAS = "schlaf-client"

    /** Nur für die Ablage im Arbeitsspeicher; PKCS12 verlangt ein Passwort. */
    private val PASSWORT = "schlaf".toCharArray()
}
