import java.io.FileInputStream
import java.util.Properties
import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing: android/key.properties (never committed; see key.properties.example)
// points at the school's upload keystore. Without it, release builds are signed
// with the debug key, which is fine for local testing but must not be distributed.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) load(FileInputStream(keystorePropertiesFile))
}
// Isolated acceptance installs can exercise the real release certificate
// alongside an existing debug-signed app, preserving its private data.
val acceptanceBuild = providers.gradleProperty("edulearnQa").orNull == "true" ||
    providers.gradleProperty("dart-defines").orNull.orEmpty().split(',').any { encoded ->
        runCatching { String(Base64.getDecoder().decode(encoded), Charsets.UTF_8) == "EDULEARN_QA=true" }
            .getOrDefault(false)
    }
// Local phase previews use a separate package, preserving installed live and QA apps.
val phaseBuild = providers.gradleProperty("dart-defines").orNull.orEmpty().split(',').any { encoded ->
    runCatching { String(Base64.getDecoder().decode(encoded), Charsets.UTF_8) == "EDULEARN_PHASE=true" }
        .getOrDefault(false)
}
val performanceBuild = providers.gradleProperty("dart-defines").orNull.orEmpty().split(',').any { encoded ->
    runCatching { String(Base64.getDecoder().decode(encoded), Charsets.UTF_8) == "EDULEARN_PERF=true" }
        .getOrDefault(false)
}

android {
    namespace = "ph.edulearn.edulearn"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = when {
            phaseBuild -> "ph.edulearn.edulearn.phase"
            performanceBuild -> "ph.edulearn.edulearn.perf"
            acceptanceBuild -> "ph.edulearn.edulearn.qa"
            else -> "ph.edulearn.edulearn"
        }
        manifestPlaceholders["appLabel"] = when {
            phaseBuild -> "EduLearn Phase"
            performanceBuild -> "EduLearn Perf"
            acceptanceBuild -> "EduLearn QA"
            else -> "EduLearn"
        }
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("android/key.properties not found: release build is signed with the DEBUG key (local testing only).")
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

