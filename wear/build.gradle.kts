plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// The version of the phone application; its build.gradle.kts counts the code the same way.
val version = file("../VERSION").readText().trim()
val code = version.split(".").map { it.toInt() }.let { (y, m, n) -> (y - 2000) * 1_000_000 + m * 10_000 + n * 10 }
val signing = System.getenv("SENTINEL_SIGNING")?.takeIf { it.isNotBlank() }?.let { file(it) }

android {
    namespace = "cz.foxikiot.sentinel.wear"
    compileSdk = 36

    defaultConfig {
        // The Data Layer connects only applications with the same id and the same signature as on the phone.
        applicationId = "cz.foxikiot.sentinel"
        minSdk = 30 // Wear OS 3
        targetSdk = 34
        versionCode = code
        versionName = version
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
        debug { applicationIdSuffix = ".debug" } // the pair of the debug build of the phone
        release { signingConfig = signingConfigs.findByName("release") }
    }

    // A test makes a Context of its own; the stubs of Android must not throw in its constructor.
    testOptions { unitTests.isReturnDefaultValues = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("androidx.wear.tiles:tiles:1.5.0")
    implementation("androidx.wear.protolayout:protolayout:1.3.0")
    implementation("androidx.wear.watchface:watchface-complications-data-source:1.2.1")
    implementation("androidx.concurrent:concurrent-futures:1.2.0") // the answers of a tile are futures
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303") // the one of Android is only a stub in a test on the computer
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        if (signing == null || !signing.resolve("sentinel-app.p12").isFile || !signing.resolve("passphrase").isFile) {
            throw GradleException("The release needs its signing key: set SENTINEL_SIGNING to the folder with it.")
        }
    }
}
