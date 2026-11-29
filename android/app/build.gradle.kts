import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// Bank SMS reading. On by default for builds we install ourselves; build the
// Play Store version with -Ppause.sms=false (no READ_SMS in the manifest).
val smsEnabled = (project.findProperty("pause.sms") as String?)?.toBoolean() ?: true

android {
    namespace = "com.afsal.upispendtracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.afsal.upispendtracker"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(24, flutter.minSdkVersion) // secure storage needs 24+
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        buildConfigField("boolean", "SMS_ENABLED", smsEnabled.toString())
        manifestPlaceholders["smsPermission"] =
            if (smsEnabled) "android.permission.READ_SMS" else "com.afsal.upispendtracker.NO_SMS"
    }

    buildFeatures {
        buildConfig = true
    }

    // Compress native libraries inside the APK: a much smaller download.
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // Sideloaded on 64-bit phones only: plugins ship other ABIs too.
            excludes += setOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
        }
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            // Signed only with the upload key. Without key.properties the APK is
            // unsigned, so a debug-signed release can never block CI updates.
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release") else null
            isMinifyEnabled = false // R8 can strip ML Kit classes used by the scanner; revisit with keep rules
            isShrinkResources = false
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
