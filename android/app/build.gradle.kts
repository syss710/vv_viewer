plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.vvviewer.vv_viewer"
    compileSdk = 36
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
        applicationId = "com.vvviewer.vv_viewer"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // 显式写 23 与 bVNC/common/pubkeyGenerator/remoteClientLib 保持一致；
        // 不能用 flutter.minSdkVersion（Flutter 3.41 默认为 24，会导致模块间 minSdk 冲突）。
        minSdk = 23
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // 仓库只带 arm64-v8a 的预编译 .so（app/src/main/jniLibs 121 个，remoteClientLib 却有 4 个 ABI）。
        // 出多 ABI 包必现 UnsatisfiedLinkError，因此 MVP 只发 arm64。
        ndk {
            abiFilters += "arm64-v8a"
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    packaging {
        resources {
            excludes += "META-INF/versions/9/OSGI-INF/MANIFEST.MF"
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.12.0")
    implementation("androidx.appcompat:appcompat:1.6.1")
    implementation(project(":bVNC"))
    implementation(project(":remoteClientLib"))
    implementation(project(":common"))
    implementation(project(":pubkeyGenerator"))
}

flutter {
    source = "../.."
}
