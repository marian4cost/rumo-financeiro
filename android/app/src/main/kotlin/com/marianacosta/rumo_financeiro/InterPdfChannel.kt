package com.marianacosta.rumo_financeiro

import android.annotation.TargetApi
import android.app.Activity
import android.graphics.RectF
import android.graphics.pdf.LoadParams
import android.graphics.pdf.PdfRenderer
import android.os.Build
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.math.abs
import kotlin.math.max

class InterPdfChannel(private val activity: Activity) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "rumo/inter_pdf").setMethodCallHandler { call, result ->
            if (call.method != "extract") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < 35) {
                result.error("pdf_version", "A leitura de PDF exige Android 15 ou superior. Selecione um CSV neste aparelho.", null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            if (bytes == null || bytes.isEmpty() || bytes.size > 16 * 1024 * 1024) {
                result.error("pdf_invalid", "O PDF deve ter até 16 MB.", null)
                return@setMethodCallHandler
            }
            val password = call.argument<String>("password")
            Thread {
                try {
                    val text = extract(bytes, password)
                    activity.runOnUiThread { result.success(text) }
                } catch (_: SecurityException) {
                    activity.runOnUiThread {
                        result.error("pdf_password", "Informe a senha do PDF para abrir o informe.", null)
                    }
                } catch (error: IllegalArgumentException) {
                    activity.runOnUiThread { result.error("pdf_invalid", error.message, null) }
                } catch (_: IOException) {
                    activity.runOnUiThread {
                        result.error("pdf_unreadable", "Não foi possível abrir este PDF.", null)
                    }
                } catch (_: RuntimeException) {
                    activity.runOnUiThread {
                        result.error("pdf_unreadable", "O texto deste PDF não pôde ser extraído.", null)
                    }
                }
            }.start()
        }
    }

    private data class Piece(val text: String, val rect: RectF)

    @TargetApi(35)
    private fun extract(bytes: ByteArray, password: String?): String {
        val file = File.createTempFile("inter-source-", ".pdf", activity.cacheDir)
        try {
            file.writeBytes(bytes)
            val fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            val pdf = try {
                val params = LoadParams.Builder().apply { if (password != null) setPassword(password) }.build()
                PdfRenderer(fd, params)
            } catch (error: Exception) {
                fd.close()
                throw error
            }
            return pdf.use { doc ->
                require(doc.pageCount <= 150) { "Use um PDF de até 150 páginas." }
                buildString {
                    for (index in 0 until doc.pageCount) {
                        doc.openPage(index).use { page ->
                            val pieces = page.textContents.flatMap { content ->
                                val lines = content.text.lineSequence().map(String::trim).filter(String::isNotEmpty).toList()
                                val rects = content.bounds
                                when {
                                    lines.isEmpty() || rects.isEmpty() -> emptyList()
                                    lines.size == rects.size -> lines.zip(rects) { text, rect -> Piece(text, rect) }
                                    else -> {
                                        val area = RectF(rects.first())
                                        rects.drop(1).forEach { area.union(it) }
                                        val step = max(1f, area.height() / lines.size)
                                        lines.mapIndexed { i, line ->
                                            val top = area.top + i * step
                                            Piece(line, RectF(area.left, top, area.right, top + step))
                                        }
                                    }
                                }
                            }
                            appendLines(pieces)
                            append('\u000c')
                            require(length <= 2_000_000) { "O PDF contém texto demais para esta importação." }
                        }
                    }
                }
            }
        } finally {
            file.delete()
        }
    }

    private fun StringBuilder.appendLines(pieces: List<Piece>) {
        val lines = mutableListOf<MutableList<Piece>>()
        for (piece in pieces.sortedBy { it.rect.centerY() }) {
            val last = lines.lastOrNull()
            if (last != null && abs(last.first().rect.centerY() - piece.rect.centerY()) <= 3f) {
                last.add(piece)
            } else {
                lines.add(mutableListOf(piece))
            }
        }
        for (line in lines) {
            var previous: RectF? = null
            for (piece in line.sortedBy { it.rect.left }) {
                previous?.let { append(if (piece.rect.left - it.right >= 9f) "  " else " ") }
                append(piece.text)
                previous = piece.rect
            }
            appendLine()
        }
    }
}
