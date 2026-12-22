# LstormPlayer 混淆保留规则（仅影响 Android release 代码/资源裁剪）
# Flutter 引擎、embedding 与官方插件均位于 io.flutter 包下，由通配规则统一保留。
-keep class com.looomix.lstormplayer.** { *; }
-keep class io.flutter.** { *; }
-keep class com.lwan.** { *; }
-dontwarn org.jetbrains.annotations.**

# Flutter 第三方插件入口与回调类（防止 R8 裁剪后反射 / JNI 找不到类）
-keep class com.alexmercerind.media_kit_video.** { *; }
-keep class com.ryanheise.audio_session.** { *; }
-keep class dev.fluttercommunity.plus.wakelock.** { *; }
-keep class com.mr.flutter.plugin.filepicker.** { *; }

# Flutter embedding 内置的 deferred components 引用 Google Play Core，本应用未启用该功能，
# 忽略缺失类警告，避免 R8 因缺少 Play Core 依赖而中断 Release 构建。
-dontwarn com.google.android.play.core.**
