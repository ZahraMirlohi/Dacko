plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.dacko.app"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.dacko.app"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    // امضای ثابت: بدون آن هر بیلد کلید تازه می‌گیرد و اندروید نصبِ روی نسخه‌ی قبلی را رد می‌کند
    val ksPath = System.getenv("KEYSTORE_PATH")
    val ksPass = System.getenv("KEYSTORE_PASSWORD")
    signingConfigs {
        if (ksPath != null && ksPass != null && File(ksPath).exists()) {
            create("dacko") {
                storeFile = File(ksPath)
                storePassword = ksPass
                keyAlias = System.getenv("KEY_ALIAS") ?: "dacko"
                keyPassword = System.getenv("KEY_PASSWORD") ?: ksPass
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("dacko") ?: signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.multidex:multidex:2.0.1")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
