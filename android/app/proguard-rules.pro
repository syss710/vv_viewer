# Suppress R8 warnings for missing java.beans classes (not available on Android)
# These classes don't exist on Android, so we add empty stubs via -keep
-keep class java.beans.** { *; }
-dontwarn java.beans.**

# sqlcipher: libsqlcipher.so 的 JNI_OnLoad 通过 GetFieldID 按名字查找
# net.sqlcipher.database.SQLiteDatabase 的字段（如 mNativeHandle）。
# R8 混淆/裁剪会改名或删除这些仅被 native 代码使用的字段，导致
# JNI_OnLoad 抛 NoSuchFieldError 并触发 ART abort（应用启动即闪退）。
-keep class net.sqlcipher.** { *; }
-dontwarn net.sqlcipher.**

# spice: libspice.so 通过 GetStaticMethodID 按名字回调 SpiceCommunicator 的静态方法
# （OnSettingsChanged / OnGraphicsUpdate / OnMouseUpdate / OnMouseMode / ShowMessage /
#  OnRemoteClipboardChanged / AddVm / LaunchVncViewer / sendMessageWithText）。
# 这些方法只被 native 代码调用，R8 混淆/裁剪会导致 NoSuchMethodError 崩溃。
-keep class com.undatech.opaque.SpiceCommunicator { *; }

# bVNC: BCFactory 用 ClassLoader.loadClass("com.iiordanov.android.bc.XXX") 按名字反射
# 创建实现类（BCActivityManagerV5 / BCGestureDetectorDefault / BCHapticDefault /
# BCMotionEvent5 / BCMotionEvent4 / BCStorageContext8 / BCStorageContext7）。
# R8 看不到这些引用就会把它们删掉，导致 RemoteCanvas.reallocateDrawable() 抛
# RuntimeException: Error instantiating → 画布位图分配失败 → SPICE 连上了却是黑屏。
-keep class com.iiordanov.android.bc.** { *; }
