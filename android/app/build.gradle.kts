plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.tresor.tresorone"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.tresor.tresorone"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion

        // versionName / versionCode are normally derived from pubspec.yaml
        // (flutter.versionName / flutter.versionCode), but we want the APK
        // shown in Android's Settings → App info to match the same value
        // that CI passes via --dart-define=APP_VERSION=…
        //
        // Resolution order:
        //   1. -PappVersion=vX.Y.Z (extra gradle property, set by CI)
        //   2. APP_VERSION environment variable (for local convenience)
        //   3. flutter.versionName fallback (from pubspec.yaml) so
        //      `flutter run` keeps working without any extra flags.
        val appVersion: String? = (project.findProperty("appVersion") as String?)
            ?: System.getenv("APP_VERSION")

        // Android requires versionCode to be a positive int that strictly
        // increases with every release. Encoding the version directly
        // (major*1_000_000 + minor*1_000 + patch) is great — except that a
        // "v0.4.5" release would compute to 4_005, lower than "v1.0.0"'s
        // 1_000_000, which the Play Store (and some package managers) would
        // refuse to accept as an upgrade.
        //
        // Solution: always offset by VERSION_CODE_BASE (10M) so that any
        // semver value above 0.0.0 keeps the property "newer code wins".
        // (Bumping past 10M would require absurd versioning and is well
        // beyond practical release history.)
        val versionNameClean: String = (appVersion ?: flutter.versionName)
            .removePrefix("v")
        val parts: List<Int> = versionNameClean
            .split('.')
            .mapNotNull { it.toIntOrNull() }
        val parsedVersionCode: Int? = when {
            parts.size >= 3 -> parts[0] * 1_000_000 + parts[1] * 1_000 + parts[2]
            parts.size == 2 -> parts[0] * 1_000_000 + parts[1] * 1_000
            parts.size == 1 -> parts[0] * 1_000_000
            else           -> null
        }
        val VERSION_CODE_BASE = 10_000_000   // > any plausible M.M.P encoding
        val computedVersionCode: Int = parsedVersionCode?.plus(VERSION_CODE_BASE)
            ?: flutter.versionCode

        versionCode = computedVersionCode
        versionName = versionNameClean
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
