plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// minSdk 与 bVNC/common/pubkeyGenerator/remoteClientLib 保持一致，取 24。
//
// 为什么是 24 而不是 23：Flutter 3.41 默认 minSdk 为 24，且 Flutter 插件链
// （shared_preferences_android 2.5.5 等）已硬性要求 24。若 app 停在 23，
// `:app:processDebugMainManifest` 会报
//   uses-sdk:minSdkVersion 23 cannot be smaller than version 24
//   declared in library [:shared_preferences_android]
// 直接构建失败。24 也是 Flutter 官方当前支持的最小 API。
//
// 为什么用局部变量间接引用而不是直接写 minSdk = 24：
// Flutter 每次构建都会跑 MinSdkVersionMigration，其正则
//   (?<=^\s*)minSdk(Version)?\s*=\s*(1[6789]|2[0123])(?=\s*(?://|$))
// 会命中「minSdk = <16~23 的字面量>」并原地改写为 minSdk = flutter.minSdkVersion。
// 当前值 24 虽已不落在正则区间内，但仍走变量名，避免将来调整回 23 时被静默改写，
// 同时保持「minSdk 由单一常量决定」的可读性。
val vvMinSdk = 24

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
        applicationId = "com.vvviewer.vv_viewer"
        // 用 vvMinSdk 间接引用（见文件顶部说明），避免被 Flutter 迁移器改写。
        minSdk = vvMinSdk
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
