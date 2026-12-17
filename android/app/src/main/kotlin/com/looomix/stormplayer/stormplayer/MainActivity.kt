package com.looomix.stormplayer.stormplayer

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * StormPlayer Android 入口：
 * 在标准 FlutterActivity 基础上增加画中画（Picture-in-Picture）桥接，
 * 对应 Dart 侧 lib/core/pip_service.dart 的 MethodChannel("stormplayer/pip")。
 */
class MainActivity : FlutterActivity() {
    private var autoPip = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enterPip" -> result.success(enterPip())
                    "setAutoPip" -> {
                        autoPip = call.arguments as? Boolean ?: false
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** 播放中按 Home 键离开时自动进入画中画。 */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (autoPip &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !isInPictureInPictureMode
        ) {
            enterPip()
        }
    }

    private fun enterPip(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) {
            return false
        }
        return try {
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
                .build()
            enterPictureInPictureMode(params)
        } catch (e: Exception) {
            false
        }
    }

    companion object {
        private const val CHANNEL = "stormplayer/pip"
    }
}