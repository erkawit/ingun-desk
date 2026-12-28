package com.ingun.desk

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** What lib/core/native.dart asks of Android. */
class Calls(private val app: App) : MethodChannel.MethodCallHandler {
    private fun open(i: Intent) {
        try {
            (MainActivity.front ?: app).startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            app.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    override fun onMethodCall(c: MethodCall, r: MethodChannel.Result) {
        when (c.method) {
            "hasStorage" -> return r.success(
                if (Build.VERSION.SDK_INT >= 30) Environment.isExternalStorageManager()
                else app.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED)
            "askStorage" ->
                if (Build.VERSION.SDK_INT >= 30) open(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:${app.packageName}")))
                else MainActivity.front?.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE, Manifest.permission.READ_EXTERNAL_STORAGE), 2)
            "machine" -> return r.success(Settings.Secure.getString(app.contentResolver, Settings.Secure.ANDROID_ID))
            "deviceName" -> return r.success(
                Settings.Global.getString(app.contentResolver, "device_name") ?: "${Build.MANUFACTURER} ${Build.MODEL}")
            "openApk" -> {
                val uri = FileProvider.getUriForFile(app, "${app.packageName}.files", File(c.argument<String>("path")!!))
                (MainActivity.front ?: app).startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            else -> return r.notImplemented()
        }
        r.success(null)
    }
}
