import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadKeyFile = rootProject.file("key.properties")
val uploadKey = Properties()
if (uploadKeyFile.isFile) {
    uploadKeyFile.inputStream().use { uploadKey.load(it) }
    for (property in listOf("storeFile", "storePassword", "keyAlias", "keyPassword")) {
        require(!uploadKey.getProperty(property).isNullOrBlank()) {
            "Set ${property} in android/key.properties."
        }
    }
}

android {
    namespace = "dev.yasithbuddhima.folderport"
    compileSdk = maxOf(36, flutter.compileSdkVersion)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "dev.yasithbuddhima.folderport"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = maxOf(36, flutter.targetSdkVersion)
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (uploadKeyFile.isFile) {
        val upload = signingConfigs.create("upload") {
            storeFile = rootProject.file(uploadKey.getProperty("storeFile"))
            storePassword = uploadKey.getProperty("storePassword")
            keyAlias = uploadKey.getProperty("keyAlias")
            keyPassword = uploadKey.getProperty("keyPassword")
        }
        buildTypes.getByName("release").signingConfig = upload
    }
}

flutter {
    source = "../.."
}
