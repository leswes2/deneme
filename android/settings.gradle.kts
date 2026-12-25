// android/settings.gradle.kts
// Maven Central 429 (rate limit) için Google mirror repoları en üste eklendi.
// google() -> gradlePluginPortal() -> google mirror -> mavenCentral() sırası.

pluginManagement {
    repositories {
        google()
        gradlePluginPortal()
        maven {
            url = uri("https://maven-central.storage-download.googleapis.com/maven2/")
        }
        mavenCentral()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        maven {
            url = uri("https://maven-central.storage-download.googleapis.com/maven2/")
        }
        mavenCentral()
    }
}

rootProject.name = "DarkRat"
include(":app")
