import java.util.Properties
import java.io.FileInputStream

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")

if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

if (localPropertiesFile.exists()) {
    localProperties.load(FileInputStream(localPropertiesFile))
}

val hasReleaseKeystore =
    keystorePropertiesFile.exists() &&
    listOf("keyAlias", "keyPassword", "storeFile", "storePassword").all { key ->
        keystoreProperties.getProperty(key) != null
    }

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
 namespace = "com.example.givelocally_app"
 compileSdk = flutter.compileSdkVersion
 ndkVersion = flutter.ndkVersion

 compileOptions {
 sourceCompatibility = JavaVersion.VERSION_17
 targetCompatibility = JavaVersion.VERSION_17
 isCoreLibraryDesugaringEnabled = true
 }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.givelocally.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] =
            localProperties.getProperty("googleMaps.apiKey", "")
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        getByName("release") {
            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

flutter {
 source = "../.."
}

dependencies {
 implementation(platform("com.google.firebase:firebase-bom:33.10.0"))
 implementation("com.google.firebase:firebase-appcheck")
 implementation("com.google.firebase:firebase-appcheck-playintegrity")
 implementation("com.google.firebase:firebase-appcheck-debug")
 implementation("com.google.firebase:firebase-auth")
 implementation("com.google.android.gms:play-services-auth:20.7.0")
 implementation("com.google.android.gms:play-services-base:18.3.0")
 
 // Required for flutter_local_notifications
 coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
