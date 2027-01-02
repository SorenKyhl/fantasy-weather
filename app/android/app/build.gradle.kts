import java.util.Base64

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

// Match BackendConfig.fromBuild. Only retain a flag, never a backend value
// or any of the other Dart defines in the generated BuildConfig.
fun backendSetting(key: String): String? =
    providers.gradleProperty("dart-defines").orNull.orEmpty()
        .split(',').asSequence().filter { it.isNotEmpty() }.map {
            String(Base64.getDecoder().decode(it), Charsets.UTF_8)
        }.lastOrNull { it.startsWith("$key=") }?.substringAfter('=')

val emulatorBackend = !backendSetting("BACKEND_EMULATOR").isNullOrEmpty()
val devBackend = !emulatorBackend && backendSetting("BACKEND") == "dev"
val backendEnabled = emulatorBackend || devBackend

if (devBackend && (file("google-services.json").isFile ||
        backendSetting("FIREBASE_API_KEY").isNullOrEmpty())) {
    // The dev flavor accepts either private Android JSON resources or
    // explicit FirebaseOptions from the shared build-time Dart defines.
    // Never package a local registration in an emulator or sample build.
    pluginManager.apply("com.google.gms.google-services")
}

android {
    namespace = "com.mcmackmedia.fantasysnowfall"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures { buildConfig = true }

    // Firebase Auth on the Android emulator reaches the Mac over HTTP.
    // Keep this exception out of builds for the sample or a real backend.
    if (emulatorBackend) {
        sourceSets.getByName("main").res.srcDir("src/emulator/res")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mcmackmedia.fantasysnowfall"
        buildConfigField("boolean", "BACKEND_ENABLED", backendEnabled.toString())
        manifestPlaceholders["backendNetworkConfig"] =
            if (emulatorBackend) "@xml/emulator_network" else "@null"
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // A targeted APK must advertise only architectures that contain
        // the engine. Otherwise the renderer and plugin JNI libraries add
        // incomplete ABIs. Flutter manages the filters itself for splits.
        val targets = providers.gradleProperty("target-platform").orNull
        if (targets != null && !providers.gradleProperty("split-per-abi").orNull.toBoolean() &&
            !providers.gradleProperty("disable-abi-filtering").orNull.toBoolean()) {
            val abis = targets.split(',').map { platform ->
                when (platform) {
                    "android-arm64" -> "arm64-v8a"
                    "android-arm" -> "armeabi-v7a"
                    "android-x64" -> "x86_64"
                    else -> error("Unsupported Android target $platform")
                }
            }
            ndk {
                abiFilters.clear()
                abiFilters.addAll(abis)
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    buildTypes {
        release {
            // Local device measurements only. There is no store key in this tree.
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

dependencies {
    testImplementation("junit:junit:4.13.2")
}
