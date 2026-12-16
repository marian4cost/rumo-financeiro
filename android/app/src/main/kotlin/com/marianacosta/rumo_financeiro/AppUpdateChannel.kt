package com.marianacosta.rumo_financeiro

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class AppUpdateChannel(private val activity: Activity) {
    private val packages = activity.packageManager
    private val packageName = activity.packageName
    private var checking = false

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "rumo/update").setMethodCallHandler { call, reply ->
            when (call.method) {
                "version" -> reply.success(packages.getPackageInfo(packageName, 0).versionName)
                "allowed" -> reply.success(canInstall())
                "settings" -> {
                    try {
                        activity.startActivity(Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName")
                        ))
                        reply.success(null)
                    } catch (_: Exception) {
                        reply.error("update_settings", "Não foi possível abrir a permissão de instalação.", null)
                    }
                }
                "install" -> {
                    val expected = call.argument<String>("sha256")
                    val version = call.argument<String>("version")
                    if (checking || expected == null || version == null) {
                        reply.error("update_request", "O pedido de instalação não está disponível.", null)
                        return@setMethodCallHandler
                    }
                    install(expected, version, reply)
                }
                else -> reply.notImplemented()
            }
        }
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packages.canRequestPackageInstalls()

    @Suppress("DEPRECATION")
    private fun install(expected: String, version: String, reply: MethodChannel.Result) {
        if (!canInstall()) {
            reply.error("update_permission", "Autorize a instalação pelo Rumo Financeiro no Android.", null)
            return
        }
        checking = true
        Thread {
            try {
                val directory = File(activity.cacheDir, "rumo-updates")
                val apk = File(directory, "update.apk").canonicalFile
                require(apk.parentFile == directory.canonicalFile && apk.isFile) { "Baixe o APK novamente." }
                require(fileHash(apk) == expected) { "A verificação de integridade do APK falhou." }
                val flags = if (Build.VERSION.SDK_INT >= 28) {
                    PackageManager.GET_SIGNING_CERTIFICATES
                } else {
                    PackageManager.GET_SIGNATURES
                }
                val installed = packages.getPackageInfo(packageName, flags)
                val candidate = packages.getPackageArchiveInfo(apk.path, flags)
                require(candidate != null && candidate.packageName == packageName) {
                    "O APK pertence a outro aplicativo."
                }
                require(candidate.versionName == version && versionCode(candidate) > versionCode(installed)) {
                    "O APK não corresponde a uma versão mais nova."
                }
                val current = signers(installed)
                require(current.isNotEmpty() && signers(candidate) == current) {
                    "A assinatura do APK difere da versão instalada."
                }

                activity.runOnUiThread {
                    try {
                        val uri = FileProvider.getUriForFile(activity, "$packageName.updates", apk)
                        val intent = Intent(Intent.ACTION_INSTALL_PACKAGE)
                            .setData(uri)
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        activity.startActivity(intent)
                        reply.success(null)
                    } catch (_: Exception) {
                        reply.error("update_installer", "Não foi possível abrir o instalador do Android.", null)
                    } finally {
                        checking = false
                    }
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    checking = false
                    reply.error(
                        "update_verify",
                        if (error is IllegalArgumentException) error.message else "Não foi possível verificar o APK.",
                        null
                    )
                }
            }
        }.start()
    }

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo): Set<String> {
        val identities = if (Build.VERSION.SDK_INT >= 28) {
            info.signingInfo?.apkContentsSigners
        } else {
            info.signatures
        }
        return identities.orEmpty().map { it.toCharsString() }.toSet()
    }

    private fun fileHash(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val bytes = ByteArray(64 * 1024)
            while (true) {
                val size = input.read(bytes)
                if (size < 0) break
                digest.update(bytes, 0, size)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
    }
}
