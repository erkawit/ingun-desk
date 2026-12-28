package com.ingun.desk

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Point
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** What lib/core/native.dart asks of Android. */
class Calls(private val app: App) : MethodChannel.MethodCallHandler {
    private val main = Handler(Looper.getMainLooper())

    @Suppress("DEPRECATION")
    private fun screen(): Point = Point().also { (app.getSystemService(Context.WINDOW_SERVICE) as WindowManager).defaultDisplay.getRealSize(it) }

    private var awake: PowerManager.WakeLock? = null

    /** The screen stays on while somebody looks at it. */
    @Suppress("DEPRECATION")
    private fun light(on: Boolean) {
        awake?.let { if (it.isHeld) it.release() }
        awake = if (!on) null else (app.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.SCREEN_DIM_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP, "ingun:desk")
            .apply { acquire(8 * 60 * 60 * 1000L) }
    }

    private fun open(i: Intent) {
        try {
            (MainActivity.front ?: app).startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            app.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    override fun onMethodCall(c: MethodCall, r: MethodChannel.Result) {
        fun at(): Pair<Float, Float> = screen().let {
            // The very edge lies outside the screen.
            ((c.argument<Double>("x")!! * it.x).toFloat().coerceIn(0f, it.x - 1f)) to ((c.argument<Double>("y")!! * it.y).toFloat().coerceIn(0f, it.y - 1f))
        }
        when (c.method) {
            "canControl" -> return r.success(Hands.me != null)
            "askControl" -> open(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
            "screen" -> return screen().let { r.success(mapOf("w" to it.x, "h" to it.y)) }
            "touchDown" -> at().let { (x, y) -> Hands.me?.touchDown(x, y) }
            "touchMove" -> at().let { (x, y) -> Hands.me?.touchMove(x, y) }
            "touchUp" -> at().let { (x, y) -> Hands.me?.touchUp(x, y) }
            "scroll" -> at().let { (x, y) ->
                val s = screen()
                Hands.me?.scroll(x, y, c.argument<Double>("dx")!!.toFloat(), c.argument<Double>("dy")!!.toFloat(), s.x, s.y)
            }
            "global" -> Hands.me?.global(c.argument<String>("what")!!)
            "type" -> Hands.me?.type(c.argument<String>("text")!!)
            "listen" -> RemoteService.listen(app, c.argument<String>("id"))
            "unlisten" -> RemoteService.listen(app, null)
            "startSharing" -> {
                light(true)
                return RemoteService.share(app, c.argument<String>("name")) { r.success(null) }
            }
            "stopSharing" -> {
                light(false)
                return RemoteService.share(app, null) { r.success(null) }
            }
            "knock" -> Notices.knock(app, c.argument<String>("name")!!)
            "toFront" -> return toFront(c.argument<String>("name")!!, r)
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

    /** Android asks about sharing the screen only over the app's own window. */
    private fun toFront(who: String, r: MethodChannel.Result) {
        if (MainActivity.front != null) return r.success(true)
        var told = false
        val tell = { ok: Boolean -> if (!told) { told = true; r.success(ok) } }
        MainActivity.waiting.add(tell)
        main.postDelayed({
            MainActivity.waiting.remove(tell)
            tell(false)
        }, 80_000)
        Notices.knock(app, who)
        // Allowed while the accessibility service is on; else the notice leads here.
        try {
            app.startActivity(Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
        }
    }
}
