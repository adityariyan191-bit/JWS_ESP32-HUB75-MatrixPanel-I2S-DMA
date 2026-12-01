plugins {
    id("com.android.application")
    id("kotlin-android")
    // Plugin Gradle Flutter harus diterapkan setelah plugin Android dan Kotlin Gradle.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.albarokah.jws_al_barokah"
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
        // CATATAN: Sesuaikan Application ID unik bila hendak merilis ke Play Store.
        applicationId = "com.albarokah.jws_al_barokah"
        // Nilai SDK dan versi mengikuti konfigurasi proyek Flutter (Android_app/pubspec.yaml).
        minSdk = 24
        targetSdk = 34
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Aktifkan R8 untuk mengecilkan kode & resource pada build rilis.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // CATATAN: Tambahkan signing config rilis khusus sebelum distribusi produksi luas.
            // Sementara memakai kunci debug agar `flutter build apk --release` langsung berjalan.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
