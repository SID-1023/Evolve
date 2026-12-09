plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val back4AppDevConfigFile = rootProject.file("../back4app.dev.json")
val back4AppDevAssetsDir = layout.buildDirectory.dir("generated/back4appDevAssets")
val prepareBack4AppDevConfig by tasks.registering {
    inputs.file(back4AppDevConfigFile).optional()
    outputs.dir(back4AppDevAssetsDir)
    doLast {
        val assetsDirectory = back4AppDevAssetsDir.get().asFile
        assetsDirectory.deleteRecursively()
        if (back4AppDevConfigFile.isFile) {
            assetsDirectory.mkdirs()
            back4AppDevConfigFile.copyTo(
                target = assetsDirectory.resolve("back4app.dev.json"),
                overwrite = true,
            )
        }
    }
}

android {
    namespace = "com.example.evolve"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.evolve"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    sourceSets.getByName("debug").assets.srcDir(back4AppDevAssetsDir)

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

tasks.matching { it.name == "mergeDebugAssets" }.configureEach {
    dependsOn(prepareBack4AppDevConfig)
}

flutter {
    source = "../.."
}
