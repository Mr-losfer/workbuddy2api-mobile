package com.losfer.wb_panel

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

class MainActivity : FlutterActivity() {

    private val channelName = "com.losfer.wb_panel/native"
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        WbNotifications.ensureChannel(this)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "configure" -> {
                        WbPrefs.saveConfig(
                            context = this,
                            url = call.argument<String>("url") ?: "",
                            key = call.argument<String>("key") ?: "",
                            name = call.argument<String>("name") ?: "",
                            interval = call.argument<Int>("interval") ?: 30,
                            background = call.argument<Boolean>("background") ?: true,
                            notify = call.argument<Boolean>("notify") ?: true,
                            rate = call.argument<Int>("rate") ?: 80,
                            mode = call.argument<String>("mode") ?: "workbuddy2api-panel",
                            authType = call.argument<String>("authType") ?: "bearer",
                            token = call.argument<String>("token") ?: ""
                        )
                        WbWorker.schedule(this)
                        result.success(true)
                    }

                    "pushSnapshot" -> {
                        val json = call.argument<String>("json")
                        if (json != null) {
                            WbPrefs.saveSnapshot(this, JSONObject(json))
                        }
                        WbWidgetUpdater.updateAll(this)
                        result.success(true)
                    }

                    "refreshWidgets" -> {
                        WbWidgetUpdater.updateAll(this)
                        result.success(true)
                    }

                    "hasNotificationPermission" -> result.success(hasNotificationPermission())

                    "requestNotificationPermission" -> {
                        if (hasNotificationPermission()) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_NOTIFICATIONS
                            )
                        } else {
                            result.success(true)
                        }
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        result.success(installApk(path))
                    }

                    "appVersion" -> result.success(packageVersionName())

                    else -> result.notImplemented()
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return NotificationManagerCompatSafe.enabled(this)
        }
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun packageVersionName(): String {
        return try {
            packageManager.getPackageInfo(packageName, 0).versionName ?: "1.0.0"
        } catch (_: Exception) {
            "1.0.0"
        }
    }

    private fun installApk(path: String): Boolean {
        val file = File(path)
        if (!file.exists()) return false

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            // 没有「安装未知应用」权限：跳到本应用的授权页，用户回来后再次点击更新即可
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName")
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Exception) {
            }
            return false
        }

        return try {
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    companion object {
        private const val REQ_NOTIFICATIONS = 4101
    }
}

/** 兼容旧版本系统的通知开关判断。 */
object NotificationManagerCompatSafe {
    fun enabled(context: android.content.Context): Boolean {
        val manager = context.getSystemService(android.content.Context.NOTIFICATION_SERVICE)
            as? NotificationManager ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.areNotificationsEnabled()
        } else {
            true
        }
    }
}

/** 通知渠道统一创建，供无 Activity 的后台任务使用。 */
object WbNotifications {
    const val CHANNEL_ID = "wb_alerts"

    fun ensureChannel(context: android.content.Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(android.content.Context.NOTIFICATION_SERVICE)
            as? NotificationManager ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "异常提醒",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "账号全部不可用、成功率骤降等紧急情况"
            enableVibration(true)
            setShowBadge(true)
        }
        manager.createNotificationChannel(channel)
    }
}
