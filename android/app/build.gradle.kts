plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/** 2026.12.008 -> 26120080: always growing, with room for a second build of one version. */
fun codeOf(version: String): Int {
    val (year, month, number) = version.split(".").map { it.toInt() }
    return (year - 2000) * 1_000_000 + month * 10_000 + number * 10
}

// The key is never in the repository: SENTINEL_SIGNING names the folder with sentinel-app.p12 and the file passphrase.
val signing = System.getenv("SENTINEL_SIGNING")?.takeIf { it.isNotBlank() }?.let { file(it) }

android {
    namespace = "cz.foxikiot.sentinel"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "cz.foxikiot.sentinel" // final: another one would be another app for Android
        minSdk = 26 // Android 8, the lowest one packages/lock_screen works with
        targetSdk = flutter.targetSdkVersion
        versionCode = codeOf(flutter.versionName)
        versionName = flutter.versionName
        manifestPlaceholders["label"] = "Sentinel App"
    }

    signingConfigs {
        if (signing != null) create("release") {
            storeFile = signing.resolve("sentinel-app.p12")
            storeType = "PKCS12"
            storePassword = signing.resolve("passphrase").readText().trim()
            keyAlias = "sentinel-app"
            keyPassword = storePassword
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug" // next to the published one, with its own data
            manifestPlaceholders["label"] = "Sentinel App debug"
        }
        release {
            signingConfig = signingConfigs.findByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            ndk {
                abiFilters.clear()
                abiFilters += listOf("arm64-v8a", "armeabi-v7a")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    // The only way a Google library gets into the app, and only into the build with a watch.
    if (providers.gradleProperty("sentinelWatch").orNull == "true") implementation(project(":watchlink"))
    implementation("com.google.zxing:core:3.5.2") // the one qr_code_scanner_plus brings
    implementation("androidx.biometric:biometric:1.1.0") // the one local_auth brings
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303") // the one of Android is only a stub in a test on the computer
}

// Without the key a release must not be built at all, not even unsigned or signed by the debug key.
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        if (signing == null || !signing.resolve("sentinel-app.p12").isFile || !signing.resolve("passphrase").isFile) {
            throw GradleException("The release needs its signing key: set SENTINEL_SIGNING to the folder with it.")
        }
    }
}
