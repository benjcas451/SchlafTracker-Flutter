import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// Version wie die Handy-App: Flutter schreibt Name und Build-Nummer aus der
// pubspec.yaml bei jedem Build in die local.properties.
val lokal = Properties()
val lokalDatei = rootProject.file("local.properties")
if (lokalDatei.exists()) {
    lokalDatei.inputStream().use { lokal.load(it) }
}

// Play verlangt je Bundle einer Veröffentlichung einen eigenen versionCode.
// Die Uhr-Variante liegt deshalb fest über der Handy-App (auch über deren
// Varianten je ABI, die Flutter mit 1000, 2000 … versetzt).
val wearVersionCodeVersatz = 1_000_000

android {
    namespace = "org.dwarftsch.schlaf.wear"
    // Wie :app (flutter.compileSdkVersion in dieser Flutter-Version).
    compileSdk = 36

    defaultConfig {
        // Dieselbe Kennung wie die Handy-App: Nur so liefert Play die Uhr-App
        // als Wear-Variante derselben App aus, und nur so ordnet die
        // Data-Layer-API beide Seiten einander zu.
        applicationId = "org.dwarftsch.schlaf"
        // Wear OS 3 ist die älteste Version, die Play noch bedient.
        minSdk = 30
        targetSdk = 36
        versionCode = wearVersionCodeVersatz +
            (lokal.getProperty("flutter.versionCode")?.toIntOrNull() ?: 1)
        versionName = lokal.getProperty("flutter.versionName") ?: "1.0.0"
    }

    buildTypes {
        release {
            // Wie :app: Einen eigenen Schlüssel gibt es noch nicht. Die Uhr-App
            // muss immer mit demselben Schlüssel signiert sein wie die
            // Handy-App, sonst verweigert die Data-Layer-API die Verbindung.
            signingConfig = signingConfigs.getByName("debug")
            // R8 verkleinert die Uhr-App deutlich. Eigene Regeln braucht es
            // nicht: Die Activity steht im Manifest, JSON wird mit festen
            // Schlüsseln über org.json gelesen, nichts über Reflection.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
        // Für die Bildschirmfotos ohne Emulator (src/testDebug): Robolectric
        // zeichnet die Oberfläche mit den echten Ressourcen der App.
        unitTests.isIncludeAndroidResources = true
        unitTests.all {
            it.systemProperty("roborazzi.test.record", "true")
            it.systemProperty(
                "mh.bildschirmfotos",
                layout.buildDirectory.dir("bildschirmfotos").get().asFile.path,
            )
            // Die gebogene Uhrzeit am oberen Rand braucht diesen Zugriff.
            it.jvmArgs("--add-opens=java.base/java.nio=ALL-UNNAMED")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.wear.compose:compose-material:1.6.2")
    implementation("androidx.wear.compose:compose-foundation:1.6.2")
    implementation("com.google.android.gms:play-services-wearable:20.0.1")

    testImplementation("junit:junit:4.13.2")
    // org.json steckt auf der Uhr im System; Tests auf der JVM brauchen eine
    // echte Fassung.
    testImplementation("org.json:json:20240303")
    // Bildschirmfotos ohne Emulator (BildschirmfotoTest).
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.84.0")
    testImplementation("androidx.compose.ui:ui-test-junit4:1.9.2")
    debugImplementation("androidx.compose.ui:ui-test-manifest:1.9.2")
}
