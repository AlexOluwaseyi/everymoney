// Release signing. The upload key's details come from app/.env.signing (see
// app/README.md, "Release builds") or from environment variables with the same
// names, which win. That file and the keystore are in .gitignore and must
// never be committed. With none of them set, release builds use the debug key:
// fine for trying a release build, not for the Play Store.
val signingEnvFile = rootProject.file("../.env.signing")
val signingEnv: Map<String, String> =
    (if (signingEnvFile.isFile) signingEnvFile.readLines() else emptyList())
        .map { it.trim() }
        .filter { !it.startsWith("#") && "=" in it }
        .associate { it.substringBefore("=").trim() to it.substringAfter("=").trim() }
val releaseSigning: Map<String, String> = listOf(
    "ANDROID_KEYSTORE_PATH",
    "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_ALIAS",
    "ANDROID_KEY_PASSWORD",
).associateWith { name ->
    providers.environmentVariable(name).orNull?.takeIf { it.isNotBlank() } ?: signingEnv[name].orEmpty()
}
val hasReleaseSigning = releaseSigning.values.any { it.isNotEmpty() }

// Stop on a half-filled setup, rather than quietly using the debug key.
if (hasReleaseSigning) {
    val missing = releaseSigning.filterValues { it.isEmpty() }.keys
    if (missing.isNotEmpty()) {
        throw GradleException(
            "Android release signing is only partly set up. Missing: ${missing.joinToString()}. " +
                "Set them in $signingEnvFile or as environment variables, or clear all four to use the debug key.",
        )
    }
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.everydaymo.everyday_mo"
    // At least 37: flutter_local_notifications (daily reminders) needs it.
    // This only sets which Android APIs the code can see; which phones the
    // app runs on is minSdk, and how it behaves on them is targetSdk.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Daily reminders (flutter_local_notifications) use newer Java date
        // APIs; desugaring makes them work on older Android versions too.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // The app's permanent identity on Android. Changing it after release
        // makes it a different app to the Play Store and to installed phones.
        applicationId = "com.everydaymo.everyday_mo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                // A relative path starts from app/, where .env.signing is.
                storeFile = signingEnvFile.parentFile.resolve(releaseSigning.getValue("ANDROID_KEYSTORE_PATH"))
                    .also { if (!it.isFile) throw GradleException("ANDROID_KEYSTORE_PATH: no keystore at $it") }
                storePassword = releaseSigning.getValue("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = releaseSigning.getValue("ANDROID_KEY_ALIAS")
                keyPassword = releaseSigning.getValue("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasReleaseSigning) "release" else "debug")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
