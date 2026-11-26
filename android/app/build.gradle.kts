import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.xevonlabs.kato"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973"
    buildToolsVersion = "35.0.0"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.xevonlabs.kato"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let {
                val f = file(it)
                if (f.exists()) f else rootProject.file(it)
            }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// Copy final APK/AAB outputs back to <projectRoot>/build/app/outputs so
// `flutter run` and `flutter build` always find them at the expected path.
val flutterOutputsDir = rootProject.projectDir.parentFile.resolve("build/app/outputs")
tasks.matching {
    it.name.startsWith("assemble") || it.name.startsWith("bundle")
}.configureEach {
    doLast {
        val srcOutputs = project.layout.buildDirectory.dir("outputs").get().asFile
        if (srcOutputs.exists()) {
            srcOutputs.copyRecursively(flutterOutputsDir, overwrite = true)
        }
    }
}

// Keep cleanMerge disabled as an extra safeguard on Windows.
tasks.matching { it.name.startsWith("cleanMerge") }.configureEach {
    enabled = false
}
