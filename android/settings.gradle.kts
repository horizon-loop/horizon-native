pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
plugins {
    // Provisions toolchains on demand: :gallery-desktop runs and packages on JetBrains Runtime (custom title bar).
    id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "horizon-native"
include(":horizon", ":horizon-a2ui", ":horizon-openui", ":gallery-mobile", ":gallery", ":gallery-desktop")
