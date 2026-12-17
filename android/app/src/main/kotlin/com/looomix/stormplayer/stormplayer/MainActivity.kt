package com.looomix.stormplayer.stormplayer

import android.app.Activity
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
 * 3. 系统文件选择器（SAF）桥接：MethodChannel("stormplayer/files")。
 *    - pickFiles 通过 ACTION_OPEN_DOCUMENT 直接返回 content:// URI 并申请持久化读权限，
 *      避免把大体积视频先复制到应用缓存目录。
 */
class MainActivity : FlutterActivity() {
    private var autoPip = false
    private var intentChannel: MethodChannel? = null
    private var pendingUri: String? = null
    private var pendingPickResult: MethodChannel.Result? = null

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
                        applyAutoEnterPip()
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILES_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFiles" -> startPickFiles(call.argument<Boolean>("multiple") ?: true, result)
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

    // ---------------------------------------------------------------------
    // SAF 文件选择
    // ---------------------------------------------------------------------

    private fun startPickFiles(multiple: Boolean, result: MethodChannel.Result) {
        // 上一次选择尚未返回时先结束它，避免回调悬挂。
        pendingPickResult?.success(emptyList<String>())
        pendingPickResult = null

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, multiple)
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
        }
        pendingPickResult = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_PICK_FILES)
        } catch (e: Exception) {
            pendingPickResult = null
            result.error("UNAVAILABLE", e.message ?: "无法打开系统文件选择器", null)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_PICK_FILES) {
            val result = pendingPickResult
            pendingPickResult = null
            if (result != null) {
                if (resultCode != Activity.RESULT_OK || data == null) {
                    result.success(emptyList<String>())
                } else {
                    val uris = mutableListOf<String>()
                    val clip = data.clipData
                    if (clip != null) {
                        for (i in 0 until clip.itemCount) {
                            clip.getItemAt(i)?.uri?.let { addPickedUri(it, uris) }
                        }
                    } else {
                        data.data?.let { addPickedUri(it, uris) }
                    }
                    result.success(uris)
                }
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun addPickedUri(uri: Uri, out: MutableList<String>) {
        out.add(uri.toString())
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: Exception) {
            // 部分 provider 不支持持久化授权，仍可在本次会话内读取。
        }
    }

    // ---------------------------------------------------------------------
    // 画中画
    // ---------------------------------------------------------------------

    /** 播放中按 Home 键离开时自动进入画中画（Android 8.0–11 走此回调）。 */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (autoPip &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
            !isInPictureInPictureMode
        ) {
            enterPip()
        }
    }

    private fun buildPipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(16, 9))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setAutoEnterEnabled(autoPip)
        }
        return builder.build()
    }

    /** Android 12+ 通过 setAutoEnterEnabled 让系统在按 Home 时自动进入小窗。 */
    private fun applyAutoEnterPip() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        if (isInPictureInPictureMode) return
        try {
            setPictureInPictureParams(buildPipParams())
        } catch (_: Exception) {
        }
    }

    private fun enterPip(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) {
            return false
        }
        return try {
            enterPictureInPictureMode(buildPipParams())
        } catch (e: Exception) {
            false
        }
    }

    companion object {
        private const val PIP_CHANNEL = "stormplayer/pip"
        private const val INTENT_CHANNEL = "stormplayer/intent"
        private const val FILES_CHANNEL = "stormplayer/files"
        private const val REQUEST_PICK_FILES = 4101
    }
}