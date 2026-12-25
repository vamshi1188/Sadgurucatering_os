package com.sadgurucatering.sadguru_catering

import android.content.pm.ApplicationInfo
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.sadgurucatering.sadguru_catering/app_info"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(
            messenger, "sadguru/worker_payments", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method != "flush") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            // flutter_secure_storage 11.2 writes with apply(). Commit a changing,
            // non-secret marker to the same preferences on a background queue
            // so a process kill immediately after POST cannot lose the UUID.
            val stores = listOf(
                "FlutterSecureKeyStorage:worker_intents",
                "FlutterSecureStorageConfiguration:worker_intents",
                "worker_intents"
            )
            val saved = stores.all { name ->
                val prefs = getSharedPreferences(name, MODE_PRIVATE)
                prefs.edit().putLong("payment_flush", prefs.getLong("payment_flush", 0) + 1).commit()
            }
            result.success(saved)
        }
        MethodChannel(
            messenger, "sadguru/owner_statements", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        ).setMethodCallHandler { call, result ->
            if (call.method != "render") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val rows = call.arguments<List<List<String>>>() ?: error("Missing statement")
                result.success(statementPdf(rows))
            } catch (_: Exception) {
                result.error("PDF_FAILED", "Could not prepare statement", null)
            }
        }
        MethodChannel(messenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "prepareApkForSharing") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                try {
                    @Suppress("DEPRECATION")
                    val applicationInfo: ApplicationInfo =
                        packageManager.getApplicationInfo(packageName, 0)
                    val installedApk = File(applicationInfo.sourceDir)
                    if (!installedApk.isFile || installedApk.length() == 0L) {
                        result.success(null)
                        return@setMethodCallHandler
                    }

                    val shareableApk = File(cacheDir, "sadguru-catering-os.apk")
                    FileInputStream(installedApk).use { input ->
                        FileOutputStream(shareableApk).use { output ->
                            input.copyTo(output)
                        }
                    }
                    result.success(shareableApk.absolutePath)
                } catch (exception: Exception) {
                    result.error(
                        "APK_UNAVAILABLE",
                        "Unable to prepare the installed application for sharing.",
                        null,
                    )
                }
            }
    }
}
