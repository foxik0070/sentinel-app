// The watch application, a build of its own so that the one of the phone never touches it: ../android/gradlew -p .
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    versionCatalogs { create("libs") { from(files("../gradle/libs.versions.toml")) } } // shared with the phone
    repositories {
        google()
        mavenCentral()
    }
}

// The same versions as android/settings.gradle.kts.
plugins {
    id("com.android.application") version "8.11.1" apply false
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
}

rootProject.name = "sentinel-wear"
