plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 显式写 23 与 bVNC/common/pubkeyGenerator/remoteClientLib 保持一致；
// 不能用 flutter.minSdkVersion（Flutter 3.41 默认为 24，会导致模块间 minSdk 冲突）。
//
// 注意：这里必须用「局部变量间接引用」而不是直接写 minSdk = 23。
// Flutter 每次构建都会跑 MinSdkVersionMigration，其正则
//   (?<=^\s*)minSdk(Version)?\s*=\s*(1[6789]|2[0123])(?=\s*(?://|$))
// 会命中「minSdk = <16~23 的字面量>」并原地改写为 minSdk = flutter.minSdkVersion。
// 走变量名后该正则不命中，23 得以保留。
val vvMinSdk = 23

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
