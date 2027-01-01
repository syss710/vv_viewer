// Top-level build file where you can add configuration options common to all sub-projects/modules.
buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        classpath("com.android.tools.build:gradle:8.9.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:1.9.22")
    }
}

allprojects {
    repositories {
        mavenLocal()
        mavenCentral()
        google()
    }
}

extra["toolsVersion"] = "35.0.0"
extra["compileApi"] = 35
extra["targetApi"] = 35
// 与各模块 defaultConfig.minSdk 保持一致（24），避免阅读时误判。
extra["minApi"] = 24

// 把 Gradle 输出目录从 android/build 重定向到仓库根 build/（Flutter 模板标准配置）。
//
// 缺失这段会导致：Gradle 把产物写到 android/app/build/outputs/apk/debug/，
// 而 flutter_tools 去 <repo>/build/app/outputs/flutter-apk/app-debug.apk 找回填的 APK，
// 于是报 "Gradle build failed to produce an .apk file"（PR1a CI build-android 失败的根因）。
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
