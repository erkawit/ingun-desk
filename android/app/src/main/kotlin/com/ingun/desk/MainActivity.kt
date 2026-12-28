package com.ingun.desk

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = App.of(this).engine()

    // The engine belongs to the app and outlives this window.
    override fun shouldDestroyEngineWithHost() = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun onResume() {
        super.onResume()
        front = this
        Notices.clearKnock(this)
        waiting.toList().forEach { it(true) }
        waiting.clear()
    }

    override fun onPause() {
        front = null
        super.onPause()
    }

    companion object {
        /** The window, while the person sees it. */
        var front: MainActivity? = null

        /** Told once the window is in front. */
        val waiting = mutableListOf<(Boolean) -> Unit>()
    }
}
