package dev.yasithbuddhima.folderport

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.Locale
import java.util.UUID
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private data class PickerRequest(val result: MethodChannel.Result, val source: File?)
    private var pending: PickerRequest? = null
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val documents = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.yasithbuddhima.folderport/documents",
        )
        channel = documents
        documents.setMethodCallHandler { call, result ->
            when (call.method) {
                "pickUploads" -> launchPicker(
                    Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                    },
                    PickerRequest(result, null),
                )
                "saveCopy" -> {
                    val path = call.argument<String>("path")
                    val source = path?.let { runCatching { File(it).canonicalFile }.getOrNull() }
                    val cache = cacheDir.canonicalPath + File.separator
                    if (source == null || !source.path.startsWith(cache) || !source.isFile) {
                        result.error("missing_copy", "The downloaded copy is unavailable.", null)
                    } else {
                        val mime = MimeTypeMap.getSingleton()
                            .getMimeTypeFromExtension(source.extension.lowercase(Locale.ROOT))
                        launchPicker(
                            Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mime ?: "application/octet-stream"
                                putExtra(Intent.EXTRA_TITLE, source.name)
                            },
                            PickerRequest(result, source),
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION")
    private fun launchPicker(intent: Intent, request: PickerRequest) {
        if (pending != null) {
            request.result.error("picker_busy", "A file picker is already open.", null)
            return
        }
        pending = request
        try {
            startActivityForResult(intent, DOCUMENT_REQUEST)
        } catch (_: Exception) {
            pending = null
            request.result.error("picker_unavailable", "Could not open Android’s file picker.", null)
        }
    }

    @Deprecated("Uses the activity result callback provided by FlutterActivity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != DOCUMENT_REQUEST) return
        val request = pending ?: return
        if (resultCode != Activity.RESULT_OK || data == null) {
            pending = null
            request.result.success(null)
            return
        }

        thread(name = "folderport-documents") {
            val outcome = runCatching {
                val source = request.source
                if (source == null) {
                    val files = data.clipData
                    val uris = if (files == null) listOfNotNull(data.data)
                        else List(files.itemCount) { files.getItemAt(it).uri }
                    if (uris.isEmpty()) null else stageUploads(uris.distinct())
                } else {
                    val destination = data.data ?: throw IOException("Missing save destination")
                    saveCopy(source, destination)
                    true
                }
            }
            runOnUiThread {
                pending = null
                outcome.fold(
                    onSuccess = { request.result.success(it) },
                    onFailure = {
                        val message = if (request.source == null) "Could not read the selected files."
                            else "Could not save the file to that location."
                        request.result.error("document_io", message, null)
                    },
                )
            }
        }
    }

    private fun stageUploads(uris: List<Uri>): Map<String, Any> {
        val directory = File(cacheDir, "sftp-upload-${UUID.randomUUID()}")
        if (!directory.mkdir()) throw IOException("Could not create upload cache")
        try {
            val files = uris.mapIndexed { index, uri ->
                val name = contentResolver.query(
                    uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null,
                )?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
                    ?: "file-${index + 1}"
                val local = File(directory, index.toString())
                val input = contentResolver.openInputStream(uri) ?: throw IOException("No input")
                input.use { from -> local.outputStream().use { to -> from.copyTo(to) } }
                mapOf("name" to name, "path" to local.path)
            }
            return mapOf("directory" to directory.path, "files" to files)
        } catch (error: Exception) {
            directory.deleteRecursively()
            throw error
        }
    }

    private fun saveCopy(source: File, destination: Uri) {
        try {
            val output = contentResolver.openOutputStream(destination, "wt")
                ?: throw IOException("No output")
            output.use { to -> source.inputStream().use { from -> from.copyTo(to) } }
        } catch (error: Exception) {
            runCatching { DocumentsContract.deleteDocument(contentResolver, destination) }
            throw error
        }
    }

    private companion object {
        const val DOCUMENT_REQUEST = 6041
    }
}
