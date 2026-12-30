package org.dwarftsch.schlaf.wear

import android.content.Intent

// Im Release-Build gibt es keine Beispieldaten: Die Uhr fragt immer das Handy
// oder den Server. Das Gegenstück für Bildschirmfotos liegt unter src/debug.

@Suppress("UNUSED_PARAMETER")
fun bildschirmfotoQuelle(intent: Intent?): SchlafQuelle? = null

@Suppress("UNUSED_PARAMETER")
fun bildschirmfotoAnsicht(intent: Intent?): StartAnsicht = StartAnsicht.STAND
