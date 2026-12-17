package com.looomix.stormplayer.stormplayer

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * StormPlayer Android 入口：
 * 1. 画中画（Picture-in-Picture）桥接：MethodChannel("stormplayer/pip")；
 * 2. 系统「打开方式 / 文件关联」桥接：MethodChannel("stormplayer/intent")。
 *    - onCreate 中接收初始 ACTION_VIEW URI（getInitialUri）；
 *    - onNewIntent（singleTask）中把新 URI 通过 opened 回调推给 Dart。
 */
class MainActivity : FlutterActivity() {
    private var autoPip = false
    private var intentChannel: MethodChannel? = null
    private var pendingUri: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleViewIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL)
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
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INTENT_CHANNEL)
        intentChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialUri" -> {
                    val uri = pendingUri
                    pendingUri = null
                    result.success(uri)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = extractViewUri(intent)
        if (uri != null) {
            pendingUri = uri
            intentChannel?.invokeMethod("opened", uri)
        }
    }

    private fun handleViewIntent(intent: Intent?) {
        val raw = extractViewUri(intent) ?: return
        val uri = Uri.parse(raw)
        // 尽量申请持久化读权限（系统文件选择器授予的 content:// URI）。
        if (uri.scheme == "content") {
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (e: SecurityException) {
                // 未授予持久化权限时忽略，URI 仍可在本次会话内读取。
            } catch (e: Exception) {
            }
        }
        pendingUri = raw
    }

    private fun extractViewUri(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action != Intent.ACTION_VIEW) return null
        val data: Uri = intent.data ?: return null
        val s = data.toString()
        return s.ifEmpty { null }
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
            val builder = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setAutoEnterEnabled(autoPip)
            }
            enterPictureInPictureMode(builder.build())
        } catch (e: Exception) {
            false
        }
    }

    companion object {
        private const val PIP_CHANNEL = "stormplayer/pip"
        private const val INTENT_CHANNEL = "stormplayer/intent"
    }
}