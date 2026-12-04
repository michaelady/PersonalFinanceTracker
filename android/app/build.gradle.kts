import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
// CI sets ZENTHO_KEY_PROPERTIES to a file under RUNNER_TEMP. Local builds use
// android/key.properties (gitignored). Neither file is committed.
val keystorePropertiesFile = listOfNotNull(
    System.getenv("ZENTHO_KEY_PROPERTIES")?.trim()?.takeIf { it.isNotEmpty() }?.let { file(it) },
    rootProject.file("key.properties"),
).firstOrNull { it.isFile }
if (keystorePropertiesFile != null) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun signingProp(name: String): String? =
    keystoreProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }

val releaseStoreFile = signingProp("storeFile")?.let { path ->
    file(path).takeIf { it.isFile }
}
val releaseStorePassword = signingProp("storePassword")
val releaseKeyAlias = signingProp("keyAlias")
val releaseKeyPassword = signingProp("keyPassword")
val hasReleaseKeystore = releaseStoreFile != null &&
    releaseStorePassword != null &&
    releaseKeyAlias != null &&
    releaseKeyPassword != null
val releaseStoreType = signingProp("storeType") ?: releaseStoreFile?.name?.let { name ->
    when {
        name.endsWith(".p12", ignoreCase = true) ||
            name.endsWith(".pfx", ignoreCase = true) -> "PKCS12"
        else -> null
    }
}
if (keystorePropertiesFile != null && !hasReleaseKeystore) {
    logger.warn(
        "Upload keystore config is incomplete or the store file is missing. " +
            "Release builds will use the debug key.",
    )
}

android {
    namespace = "com.zentho.zentho"
    // Play requires new apps/updates to target API 36 (Android 16) as of 31 Aug 2026.
    compileSdk = maxOf(flutter.compileSdkVersion, 36)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.zentho.zentho"
        minSdk = flutter.minSdkVersion
        targetSdk = maxOf(flutter.targetSdkVersion, 36)
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            val alias = releaseKeyAlias!!
            val keyPass = releaseKeyPassword!!
            val store = releaseStoreFile!!
            val storePass = releaseStorePassword!!
            val type = releaseStoreType
            create("release") {
                keyAlias = alias
                keyPassword = keyPass
                storeFile = store
                storePassword = storePass
                if (type != null) {
                    storeType = type
                }
            }
        }
    }

    val androidOptimizeRules = getDefaultProguardFile("proguard-android-optimize.txt")

    buildTypes {
        release {
            // Upload-key signing when ZENTHO_KEY_PROPERTIES or android/key.properties
            // points at a keystore. Otherwise the debug key, so forks and PRs
            // without the GitHub secrets still build. Do not upload a debug-signed
            // AAB to Play.
            signingConfig =
                if (hasReleaseKeystore) {
                    signingConfigs.getByName("release")
                } else {
                    signingConfigs.getByName("debug")
                }
            isDebuggable = false
            // R8 writes mapping.txt and AGP packs it into the AAB as
            // BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map.
            // The Flutter plugin also registers its rules when shrink is on.
            // Resource shrinking stays off so Flutter assets are not stripped.
            isMinifyEnabled = true
            isShrinkResources = false
            proguardFiles(androidOptimizeRules, "proguard-rules.pro")
            // Native symbol tables for Play Console, extracted from the .so
            // files. The shipped libraries stay stripped.
            ndk {
                debugSymbolLevel = "FULL"
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
