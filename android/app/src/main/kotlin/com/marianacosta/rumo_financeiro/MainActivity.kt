package com.marianacosta.rumo_financeiro

import android.app.Activity
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    private class DocumentRequest(val reply: MethodChannel.Result, val bytes: ByteArray?)
    private var request: DocumentRequest? = null
    private val documentRequestCode = 1200
    private val fileSizeLimit = 16 * 1024 * 1024

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        InterPdfChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        AppUpdateChannel(this).register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rumo/documents")
            .setMethodCallHandler { call, result ->
                if (request != null) {
                    result.error("busy", "Já existe uma seleção em andamento.", null)
                    return@setMethodCallHandler
                }
                val save = call.method == "save"
                if (!save && call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("bytes")
                if (save && bytes == null) {
                    result.error("invalid", "Sem conteúdo para exportar.", null)
                    return@setMethodCallHandler
                }
                val intent = Intent(if (save) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(if (save) call.argument<String>("mime") ?: "application/octet-stream" else "*/*")
                if (save) intent.putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                request = DocumentRequest(result, bytes)
                try {
                    startActivityForResult(intent, documentRequestCode)
                } catch (_: Exception) {
                    request = null
                    result.error("picker", "O Android não encontrou um seletor de arquivos.", null)
                }
            }
    }

    @Deprecated("Document picker results are delivered by FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != documentRequestCode) return
        val current = request ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            request = null
            current.reply.success(null)
            return
        }
        Thread {
            try {
                val answer = if (current.bytes != null) {
                    contentResolver.openOutputStream(uri, "wt").use { stream ->
                        requireNotNull(stream).write(current.bytes)
                    }
                    true
                } else {
                    mapOf("name" to fileName(uri), "bytes" to readDocument(uri))
                }
                runOnUiThread {
                    request = null
                    current.reply.success(answer)
                }
            } catch (error: Exception) {
                runOnUiThread {
                    request = null
                    current.reply.error("io", error.message ?: "Falha ao acessar o arquivo.", null)
                }
            }
        }.start()
    }

    private fun readDocument(uri: Uri): ByteArray {
        return contentResolver.openInputStream(uri).use { stream ->
            val input = requireNotNull(stream)
            val buffer = ByteArray(8192)
            val output = ByteArrayOutputStream()
            while (true) {
                val size = input.read(buffer)
                if (size < 0) break
                require(output.size() + size <= fileSizeLimit) { "O arquivo excede 16 MB." }
                output.write(buffer, 0, size)
            }
            output.toByteArray()
        }
    }

    private fun fileName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
            ?: uri.lastPathSegment.orEmpty()
}
