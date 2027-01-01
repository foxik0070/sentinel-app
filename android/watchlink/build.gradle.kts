// The phone side of the watch: part of the app only in the build with a watch, see settings.gradle.kts.
plugins {
    id("com.android.library")
    id("kotlin-android")
}

android {
    namespace = "cz.foxikiot.sentinel.watchlink"
    compileSdk = 36
    defaultConfig { minSdk = 26 }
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
    testImplementation("junit:junit:4.13.2")
}
