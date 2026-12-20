package app.lyr.player

import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hosts the Flutter UI. Extends AudioServiceActivity so audio_service can bind
 * to the activity, and exposes a tiny channel used by the in-app updater.
 */
class MainActivity : AudioServiceActivity() {
    private val channelName = "app.lyr/updater"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("BAD_ARGS", "Missing APK path", null)
                        } else {
                            try {
                                installApk(path, result)
                            } catch (error: Exception) {
                                result.error(
                                    "INSTALL_FAILED",
                                    error.message ?: "Could not start the installer",
                                    null,
                                )
                            }
                        }
                    }
                    "openInstallPermissionSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("NO_SETTINGS", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Streams the verified APK into a PackageInstaller session and commits it.
     * Android shows its own confirmation screen; the user must have granted
     * "Install unknown apps" for this app first.
     */
    private fun installApk(path: String, result: MethodChannel.Result) {
        val apkFile = File(path)
        if (!apkFile.exists() || !apkFile.isFile) {
            result.error("NO_FILE", "The downloaded update file is missing", null)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            result.error("PERMISSION_REQUIRED", "Install unknown apps permission is required", null)
            return
        }

        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setSize(apkFile.length())
        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)
        try {
            apkFile.inputStream().use { input ->
                session.openWrite("base.apk", 0, apkFile.length()).use { output ->
                    input.copyTo(output)
                    session.fsync(output)
                }
            }
            val callback = Intent(this, ApkInstallReceiver::class.java)
                .setAction(ApkInstallReceiver.ACTION_INSTALL_STATUS)
            val pendingIntent = android.app.PendingIntent.getBroadcast(
                this,
                sessionId,
                callback,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_MUTABLE,
            )
            session.commit(pendingIntent.intentSender)
            result.success(true)
        } catch (error: Exception) {
            session.abandon()
            result.error(
                "INSTALL_FAILED",
                error.message ?: "Could not write the update package",
                null,
            )
        } finally {
            session.close()
        }
    }
}
