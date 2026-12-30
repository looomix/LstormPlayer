package com.looomix.lstormplayer

import android.Manifest
import android.app.Activity
import android.app.PictureInPictureParams
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * LstormPlayer Android 入口：
 * 1. 画中画（Picture-in-Picture）桥接：MethodChannel("lstormplayer/pip")；
 * 2. 系统「打开方式 / 文件关联」桥接：MethodChannel("lstormplayer/intent")。
 *    - onCreate 中接收初始 ACTION_VIEW URI（getInitialUri）；
 *    - onNewIntent（singleTask）中把新 URI 通过 opened 回调推给 Dart。
 * 3. 系统文件选择器（SAF）桥接：MethodChannel("lstormplayer/files")。
 *    - pickFiles 通过 ACTION_OPEN_DOCUMENT 直接返回 content:// URI 并申请持久化读权限，
 *      避免把大体积视频先复制到应用缓存目录。
 */
class MainActivity : FlutterActivity() {
    private var autoPip = false
    private var pipAspect: Rational = Rational(16, 9)
    private var intentChannel: MethodChannel? = null
    private var intentListening = false
    private var pendingUri: String? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleViewIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enterPip" -> {
                        call.argument<Double>("aspect")?.let { pipAspect = aspectToRational(it) }
                        result.success(enterPip())
                    }
                    "setAutoPip" -> {
                        val args = call.arguments
                        if (args is Map<*, *>) {
                            autoPip = args["enabled"] as? Boolean ?: false
                            (args["aspect"] as? Number)?.toDouble()?.let {
                                pipAspect = aspectToRational(it)
                            }
                        } else {
                            autoPip = args as? Boolean ?: false
                        }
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
                    // Dart 已注册 opened 回调：此后新意图直接推送，不必再留在 pendingUri。
                    intentListening = true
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
                    "displayNames" -> {
                        val uris = call.argument<List<String>>("uris") ?: emptyList()
                        result.success(uris.map { resolveDisplayName(it) })
                    }
                    "requestMediaPermissions" -> requestMediaPermissions(result)
                    "readBytes" -> readUriBytes(
                        call.argument<String>("uri"),
                        result
                    )
                    "saveImage" -> saveImageToGallery(
                        call.argument<ByteArray>("bytes") ?: ByteArray(0),
                        call.argument<String>("name") ?: "storm.png",
                        call.argument<String>("mime") ?: "image/png",
                        result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = extractViewUri(intent) ?: return
        acceptViewUri(uri)
        val channel = intentChannel
        if (channel != null && intentListening) {
            // Dart 侧已注册监听：直接推送，避免旧 URI 残留在 pendingUri 中。
            pendingUri = null
            channel.invokeMethod("opened", uri)
        }
    }

    private fun handleViewIntent(intent: Intent?) {
        val raw = extractViewUri(intent) ?: return
        acceptViewUri(raw)
    }

    /// 记录外部打开 URI，并尽量申请持久化读权限（系统文件选择器授予的 content:// URI）。
    private fun acceptViewUri(raw: String) {
        val uri = Uri.parse(raw)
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

    /** 读取 content:// / file URI 字节（供 M3U 播放列表导入），限制 8MB 防止误选大文件。 */
    private fun readUriBytes(raw: String?, result: MethodChannel.Result) {
        if (raw.isNullOrEmpty()) {
            result.error("INVALID", "empty uri", null)
            return
        }
        try {
            val uri = Uri.parse(raw)
            val bytes = contentResolver.openInputStream(uri)?.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                var total = 0
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    total += n
                    if (total > MAX_PLAYLIST_BYTES) {
                        throw IllegalStateException("file too large")
                    }
                    out.write(buffer, 0, n)
                }
                out.toByteArray()
            }
            if (bytes == null) {
                result.error("FAILED", "cannot open uri", null)
            } else {
                result.success(bytes)
            }
        } catch (e: Exception) {
            result.error("FAILED", e.message ?: "read failed", null)
        }
    }

    // ---------------------------------------------------------------------
    // 截图保存到系统相册（MediaStore，Android 10+ 无需存储权限）
    // ---------------------------------------------------------------------

    private fun saveImageToGallery(
        bytes: ByteArray,
        name: String,
        mime: String,
        result: MethodChannel.Result
    ) {
        if (bytes.isEmpty()) {
            result.error("INVALID", "empty image", null)
            return
        }
        try {
            val resolver = contentResolver
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                put(MediaStore.Images.Media.MIME_TYPE, mime)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(
                        MediaStore.Images.Media.RELATIVE_PATH,
                        "${Environment.DIRECTORY_PICTURES}/LstormPlayer"
                    )
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
            }
            val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("MediaStore insert failed")
            try {
                val out = resolver.openOutputStream(uri)
                    ?: throw IllegalStateException("openOutputStream failed")
                out.use { it.write(bytes) }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val done = ContentValues().apply {
                        put(MediaStore.Images.Media.IS_PENDING, 0)
                    }
                    resolver.update(uri, done, null, null)
                }
            } catch (e: Exception) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {
                }
                throw e
            }
            val displayPath =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    "${Environment.DIRECTORY_PICTURES}/LstormPlayer/$name"
                } else {
                    "${Environment.DIRECTORY_PICTURES}/$name"
                }
            result.success(displayPath)
        } catch (e: Exception) {
            result.error("FAILED", e.message ?: "save image failed", null)
        }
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

    // ---------------------------------------------------------------------
    // 媒体读取运行时权限（Android 6+；13+ 使用细分媒体权限）
    // ---------------------------------------------------------------------

    private fun missingMediaPermissions(): List<String> {
        val needed = mutableListOf<String>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(Manifest.permission.READ_MEDIA_VIDEO) !=
                PackageManager.PERMISSION_GRANTED
            ) needed.add(Manifest.permission.READ_MEDIA_VIDEO)
            if (checkSelfPermission(Manifest.permission.READ_MEDIA_AUDIO) !=
                PackageManager.PERMISSION_GRANTED
            ) needed.add(Manifest.permission.READ_MEDIA_AUDIO)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
                checkSelfPermission("android.permission.READ_MEDIA_VISUAL_USER_SELECTED") !=
                PackageManager.PERMISSION_GRANTED
            ) needed.add("android.permission.READ_MEDIA_VISUAL_USER_SELECTED")
        } else {
            if (checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) !=
                PackageManager.PERMISSION_GRANTED
            ) needed.add(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        return needed
    }

    private fun hasAnyMediaAccess(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            // 仅当视频或音频权限真正授予时才算完整媒体访问；Android 14 的
            // READ_MEDIA_VISUAL_USER_SELECTED 只代表用户挑选了部分照片/视频，
            // 不能据此跳过 VIDEO/AUDIO 权限申请，否则媒体库扫描会漏掉文件。
            return checkSelfPermission(Manifest.permission.READ_MEDIA_VIDEO) ==
                PackageManager.PERMISSION_GRANTED ||
                checkSelfPermission(Manifest.permission.READ_MEDIA_AUDIO) ==
                PackageManager.PERMISSION_GRANTED
        }
        return checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun requestMediaPermissions(result: MethodChannel.Result) {
        if (hasAnyMediaAccess()) {
            result.success(true)
            return
        }
        val needed = missingMediaPermissions()
        if (needed.isEmpty()) {
            result.success(true)
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        try {
            requestPermissions(needed.toTypedArray(), REQUEST_MEDIA_PERMISSIONS)
        } catch (e: Exception) {
            pendingPermissionResult = null
            result.success(false)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_MEDIA_PERMISSIONS) {
            val callback = pendingPermissionResult
            pendingPermissionResult = null
            callback?.success(hasAnyMediaAccess())
        }
    }

    /** 解析 content:// URI 的真实文件名（MediaStore 等 provider 的 URI 不含文件名）。 */
    private fun resolveDisplayName(raw: String): String {
        val uri = try {
            Uri.parse(raw)
        } catch (_: Exception) {
            return ""
        }
        if (uri.scheme != "content") return uri.lastPathSegment ?: ""
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0) {
                        val name = cursor.getString(index)
                        if (!name.isNullOrEmpty()) return name
                    }
                }
            }
        } catch (_: Exception) {
            // 无权限或 provider 不支持查询：返回空串，Dart 侧不缓存失败结果，
            // 待授权后再次调用即可拿到真实文件名（不能回退成数字 id 并缓存）。
        }
        return ""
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

    /**
     * 把宽高比（宽 / 高）换算成画中画可接受的 Rational：
     * 限制在系统允许的 1:2.39 ~ 2.39:1 区间内，并约分避免数值溢出。
     */
    private fun aspectToRational(aspect: Double): Rational {
        val safe = aspect.coerceIn(1.0 / 2.39, 2.39)
        val rawNum = Math.round(safe * 10000).toInt().coerceAtLeast(1)
        val rawDen = 10000
        var a = rawNum
        var b = rawDen
        while (b != 0) {
            val t = a % b
            a = b
            b = t
        }
        val g = if (a == 0) 1 else a
        return Rational((rawNum / g).coerceAtLeast(1), (rawDen / g).coerceAtLeast(1))
    }

    private fun buildPipParams(): PictureInPictureParams {
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(pipAspect)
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
        private const val PIP_CHANNEL = "lstormplayer/pip"
        private const val INTENT_CHANNEL = "lstormplayer/intent"
        private const val FILES_CHANNEL = "lstormplayer/files"
        private const val REQUEST_PICK_FILES = 4101
        private const val REQUEST_MEDIA_PERMISSIONS = 4102
        private const val MAX_PLAYLIST_BYTES = 8 * 1024 * 1024
    }
}