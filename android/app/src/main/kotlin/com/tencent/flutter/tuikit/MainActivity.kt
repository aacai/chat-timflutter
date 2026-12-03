package com.tencent.flutter.tuikit

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "chat_timflutter/downloads"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToDownloads" -> saveToDownloads(call, result)
                    "openWithSystem" -> openWithSystem(call, result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun saveToDownloads(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val rawName = call.argument<String>("displayName")
            ?: path?.substringAfterLast('/', "download")
        if (path.isNullOrBlank() || rawName.isNullOrBlank()) {
            result.error("INVALID_ARGUMENT", "缺少文件路径或文件名", null)
            return
        }
        val source = File(path)
        if (!source.exists() || source.length() == 0L) {
            result.error("EMPTY_FILE", "本地文件不存在或为空", null)
            return
        }
        val name = safeName(rawName)
        val mime = mimeOf(name)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, mime)
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            if (uri == null) {
                result.error("INSERT_FAILED", "无法在下载目录创建文件", null)
                return
            }
            try {
                val out = contentResolver.openOutputStream(uri)
                    ?: throw IllegalStateException("无法打开下载目录输出流")
                FileInputStream(source).use { input ->
                    out.use { output -> input.copyTo(output) }
                }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
                result.success(uri.toString())
            } catch (e: Exception) {
                contentResolver.delete(uri, null, null)
                result.error("WRITE_FAILED", e.message, null)
            }
        } else {
            val dir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).absolutePath
            )
            if (!dir.exists()) dir.mkdirs()
            val target = uniqueFile(File(dir, name))
            try {
                FileInputStream(source).use { input ->
                    FileOutputStream(target).use { output -> input.copyTo(output) }
                }
                result.success(target.absolutePath)
            } catch (e: Exception) {
                result.error("WRITE_FAILED", e.message, null)
            }
        }
    }

    private fun openWithSystem(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrBlank()) {
            result.error("INVALID_ARGUMENT", "缺少文件路径", null)
            return
        }
        val file = File(path)
        if (!file.exists() || file.length() == 0L) {
            result.error("EMPTY_FILE", "本地文件不存在或为空", null)
            return
        }
        val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        } else {
            Uri.fromFile(file)
        }
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mimeOf(file.name))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("OPEN_FAILED", e.message, null)
        }
    }

    private fun safeName(name: String): String =
        name.replace(Regex("""[\\/:*?"<>|]"""), "_").ifEmpty { "download" }

    private fun mimeOf(name: String): String = when (name.substringAfterLast('.', "").lowercase()) {
        "apk" -> "application/vnd.android.package-archive"
        "pdf" -> "application/pdf"
        "zip" -> "application/zip"
        "rar" -> "application/vnd.rar"
        "7z" -> "application/x-7z-compressed"
        "txt" -> "text/plain"
        "json" -> "application/json"
        "html", "htm" -> "text/html"
        "mp3" -> "audio/mpeg"
        "mp4" -> "video/mp4"
        "png" -> "image/png"
        "jpg", "jpeg" -> "image/jpeg"
        "gif" -> "image/gif"
        else -> "application/octet-stream"
    }

    private fun uniqueFile(file: File): File {
        if (!file.exists()) return file
        val ext = file.extension
        val base = file.nameWithoutExtension
        var index = 1
        var candidate = File(file.parentFile, if (ext.isEmpty()) "$base($index)" else "$base($index).$ext")
        while (candidate.exists()) {
            index++
            candidate = File(file.parentFile, if (ext.isEmpty()) "$base($index)" else "$base($index).$ext")
        }
        return candidate
    }
}
