# LstormPlayer 混淆保留规则（仅影响 Android release 代码/资源裁剪）
-keep class com.looomix.lstormplayer.** { *; }
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.lwan.** { *; }
-dontwarn org.jetbrains.annotations.**
