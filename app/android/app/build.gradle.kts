import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The permanent release key lives outside the repo. android/key.properties
// (git-ignored) says where it is and holds its password. Without that file,
// release builds fall back to the debug key so anyone can still build the app,
// but such a build can't update an install signed with the permanent key.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "app.spillthebills.spill_the_bills"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Needed by flutter_local_notifications (bill reminders).
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "app.spillthebills.spill_the_bills"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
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
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                logger.warn("android/key.properties not found: signing the release build with the debug key.")
                signingConfigs.getByName("debug")
            }
        }
    }

    // A build for one kind of phone (`flutter build apk --target-platform
    // android-arm64`, also what `flutter run` asks for) packs the native
    // libraries of that kind only. Flutter leaves its own out by itself, but
    // the plugins' (SQLite, JNI) come for every kind: 3 MB the phone never
    // loads. The all-phones build names three platforms and keeps them all.
    val onePhoneKind = mapOf(
        "android-arm" to "armeabi-v7a",
        "android-arm64" to "arm64-v8a",
        "android-x64" to "x86_64",
    )[project.findProperty("target-platform") as String?]
    if (onePhoneKind != null && project.findProperty("split-per-abi") != "true") {
        buildTypes.configureEach {
            ndk.abiFilters.clear()
            ndk.abiFilters.add(onePhoneKind)
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // Needed by flutter_local_notifications (bill reminders).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
