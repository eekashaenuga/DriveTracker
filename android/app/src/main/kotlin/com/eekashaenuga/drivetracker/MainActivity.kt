package com.eekashaenuga.drivetracker

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingAttachmentPickResult: MethodChannel.Result? = null
    private var pendingBackupPickResult: MethodChannel.Result? = null
    private var pendingSaveRequest: PendingSaveRequest? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "drivetracker/notification_settings")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") { result.notImplemented() }
                else {
                    try {
                        startActivity(Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) { result.success(false) }
                }
            }

        // "Send feedback": hands a draft to the user's email app. No permission
        // is needed and nothing is sent or tracked by the app itself.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "drivetracker/feedback")
            .setMethodCallHandler { call, result ->
                if (call.method != "email") { result.notImplemented() }
                else {
                    val to = call.argument<String>("to") ?: ""
                    val subject = call.argument<String>("subject") ?: ""
                    val uri = Uri.parse("mailto:" + Uri.encode(to) + "?subject=" + Uri.encode(subject))
                    try {
                        startActivity(Intent(Intent.ACTION_SENDTO, uri))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) { result.success(false) }
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "drivetracker/reports")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "cacheRoot" -> {
                        val root = File(cacheDir, "reports")
                        root.mkdirs()
                        result.success(root.absolutePath)
                    }
                    "save" -> saveFile(call.argument<String>("sourcePath"), call.argument<String>("suggestedName"), call.argument<String>("mimeType"), result, background = true)
                    "open", "share" -> {
                        try {
                            val path = call.argument<String>("path") ?: throw IllegalArgumentException("Missing report")
                            val file = File(path).canonicalFile
                            val root = File(cacheDir, "reports").canonicalFile
                            val mime = call.argument<String>("mimeType")
                            if (!file.path.startsWith(root.path + File.separator) || !file.isFile ||
                                mime !in listOf("application/pdf", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")) {
                                throw IllegalArgumentException("Report is unavailable")
                            }
                            val uri = FileProvider.getUriForFile(this, "$packageName.attachments", file)
                            val intent = if (call.method == "share") Intent(Intent.ACTION_SEND).apply {
                                type = mime
                                putExtra(Intent.EXTRA_STREAM, uri)
                                clipData = android.content.ClipData.newRawUri("Vehnora report", uri)
                            } else Intent(Intent.ACTION_VIEW).apply { setDataAndType(uri, mime) }
                            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            startActivity(if (call.method == "share") Intent.createChooser(intent, "Share vehicle report") else intent)
                            result.success(true)
                        } catch (_: ActivityNotFoundException) { result.success(false) }
                        catch (_: Exception) { result.error("report_unavailable", "Could not open or share the generated report.", null) }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ATTACHMENTS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "managedRoot" -> {
                    val root = File(filesDir, "drive_tracker")
                    root.mkdirs()
                    result.success(root.absolutePath)
                }
                "pickAttachment" -> pickAttachment(result)
                "openAttachment" -> {
                    val path = call.argument<String>("path")
                    val mimeType = call.argument<String>("mimeType")
                    if (path == null) {
                        result.error("missing_path", "Attachment path is required.", null)
                    } else {
                        openAttachment(path, mimeType, result)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DATA_SAFETY_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickBackupFile" -> pickBackupFile(result)
                "saveFile" -> saveFile(
                    call.argument<String>("sourcePath"),
                    call.argument<String>("suggestedName"),
                    call.argument<String>("mimeType"),
                    result
                )
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Android API, but still compatible with FlutterActivity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            PICK_ATTACHMENT_REQUEST -> handleAttachmentPickResult(resultCode, data)
            PICK_BACKUP_REQUEST -> handleBackupPickResult(resultCode, data)
            SAVE_FILE_REQUEST -> handleSaveFileResult(resultCode, data)
            else -> super.onActivityResult(requestCode, resultCode, data)
        }
    }

    private fun handleAttachmentPickResult(resultCode: Int, data: Intent?) {
        val result = pendingAttachmentPickResult ?: return
        pendingAttachmentPickResult = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }

        val uri = data?.data
        if (uri == null) {
            result.success(null)
            return
        }

        try {
            val info = copyPickedUriToCache(uri, "picked_attachments", "picked_", "Attachment")
            result.success(info)
        } catch (error: Exception) {
            result.error("pick_failed", error.message ?: "Could not read selected file.", null)
        }
    }

    private fun handleBackupPickResult(resultCode: Int, data: Intent?) {
        val result = pendingBackupPickResult ?: return
        pendingBackupPickResult = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }

        val uri = data?.data
        if (uri == null) {
            result.success(null)
            return
        }

        try {
            val info = copyPickedUriToCache(uri, "picked_backups", "backup_", "DriveTracker backup")
            result.success(info)
        } catch (error: Exception) {
            result.error("pick_failed", error.message ?: "Could not read selected backup.", null)
        }
    }

    private fun handleSaveFileResult(resultCode: Int, data: Intent?) {
        val request = pendingSaveRequest ?: return
        pendingSaveRequest = null
        if (resultCode != Activity.RESULT_OK) {
            request.result.success(null)
            return
        }

        val uri = data?.data
        if (uri == null) {
            request.result.success(null)
            return
        }

        val copyReport = {
        try {
            val sourceFile = File(request.sourcePath)
            if (!sourceFile.exists()) {
                throw IllegalStateException("Generated file could not be found.")
            }
            contentResolver.openOutputStream(uri).use { output ->
                if (output == null) {
                    throw IllegalStateException("Selected destination could not be opened.")
                }
                sourceFile.inputStream().use { input -> input.copyTo(output) }
            }
            val value = mapOf("displayName" to (displayNameFor(uri) ?: request.suggestedName))
            runOnUiThread { request.result.success(value) }
        } catch (error: Exception) {
            runOnUiThread { request.result.error("save_failed", error.message ?: "Could not save file.", null) }
        }
        }
        if (request.background) Thread { copyReport() }.start() else copyReport()

    }

    private fun pickAttachment(result: MethodChannel.Result) {
        if (pendingAttachmentPickResult != null) {
            result.error("pick_in_progress", "Another file picker is already open.", null)
            return
        }

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("application/pdf", "image/jpeg", "image/png")
            )
        }
        try {
            pendingAttachmentPickResult = result
            startActivityForResult(intent, PICK_ATTACHMENT_REQUEST)
        } catch (error: ActivityNotFoundException) {
            pendingAttachmentPickResult = null
            result.error("picker_unavailable", "No file picker is available.", null)
        }
    }

    private fun pickBackupFile(result: MethodChannel.Result) {
        if (pendingBackupPickResult != null) {
            result.error("pick_in_progress", "Another file picker is already open.", null)
            return
        }

        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf(
                    "application/vnd.drivetracker.backup",
                    "application/zip",
                    "application/octet-stream",
                    "application/x-zip-compressed"
                )
            )
        }
        try {
            pendingBackupPickResult = result
            startActivityForResult(intent, PICK_BACKUP_REQUEST)
        } catch (error: ActivityNotFoundException) {
            pendingBackupPickResult = null
            result.error("picker_unavailable", "No file picker is available.", null)
        }
    }

    private fun saveFile(
        sourcePath: String?,
        suggestedName: String?,
        mimeType: String?,
        result: MethodChannel.Result,
        background: Boolean = false
    ) {
        if (pendingSaveRequest != null) {
            result.error("save_in_progress", "Another save dialog is already open.", null)
            return
        }
        if (sourcePath.isNullOrBlank() || suggestedName.isNullOrBlank()) {
            result.error("missing_file", "A generated file and name are required.", null)
            return
        }

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType ?: "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, suggestedName)
        }
        try {
            pendingSaveRequest = PendingSaveRequest(result, sourcePath, suggestedName, background)
            startActivityForResult(intent, SAVE_FILE_REQUEST)
        } catch (error: ActivityNotFoundException) {
            pendingSaveRequest = null
            result.error("save_unavailable", "No file save destination is available.", null)
        }
    }

    private fun copyPickedUriToCache(
        uri: Uri,
        directoryName: String,
        prefix: String,
        fallbackName: String
    ): Map<String, Any?> {
        val displayName = displayNameFor(uri) ?: fallbackName
        val mimeType = contentResolver.getType(uri)
        val extension = extensionFor(displayName, mimeType)
        val tempDir = File(cacheDir, directoryName)
        tempDir.mkdirs()
        val tempFile = File.createTempFile(prefix, ".$extension", tempDir)
        contentResolver.openInputStream(uri).use { input ->
            if (input == null) {
                throw IllegalStateException("Selected file could not be opened.")
            }
            tempFile.outputStream().use { output -> input.copyTo(output) }
        }
        return mapOf(
            "path" to tempFile.absolutePath,
            "fileName" to displayName,
            "mimeType" to mimeType,
            "fileSize" to tempFile.length()
        )
    }

    private fun openAttachment(path: String, mimeType: String?, result: MethodChannel.Result) {
        val file = File(path)
        if (!file.exists()) {
            result.success(false)
            return
        }

        val uri = FileProvider.getUriForFile(this, "$packageName.attachments", file)
        val resolvedMime = mimeType ?: mimeTypeForFile(file.name)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, resolvedMime ?: "*/*")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            startActivity(intent)
            result.success(true)
        } catch (error: ActivityNotFoundException) {
            result.success(false)
        } catch (error: Exception) {
            result.error("open_failed", error.message ?: "Could not open attachment.", null)
        }
    }

    private fun displayNameFor(uri: Uri): String? {
        var cursor: Cursor? = null
        try {
            cursor = contentResolver.query(uri, null, null, null, null)
            if (cursor != null && cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) {
                    return cursor.getString(index)
                }
            }
        } finally {
            cursor?.close()
        }
        return uri.lastPathSegment?.substringAfterLast('/')
    }

    private fun extensionFor(displayName: String, mimeType: String?): String {
        val fromName = displayName.substringAfterLast('.', "").lowercase()
        if (fromName.isNotBlank()) {
            return fromName
        }
        return when (mimeType) {
            "application/pdf" -> "pdf"
            "image/jpeg" -> "jpg"
            "image/png" -> "png"
            else -> "bin"
        }
    }

    private fun mimeTypeForFile(fileName: String): String? {
        val extension = fileName.substringAfterLast('.', "").lowercase()
        if (extension.isBlank()) {
            return null
        }
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
    }

    companion object {
        private const val ATTACHMENTS_CHANNEL = "drivetracker/attachments"
        private const val DATA_SAFETY_CHANNEL = "drivetracker/data_safety"
        private const val PICK_ATTACHMENT_REQUEST = 6406
        private const val PICK_BACKUP_REQUEST = 6407
        private const val SAVE_FILE_REQUEST = 6408
    }

    private data class PendingSaveRequest(
        val result: MethodChannel.Result,
        val sourcePath: String,
        val suggestedName: String,
        val background: Boolean = false
    )
}
