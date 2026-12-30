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

