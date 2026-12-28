package com.ingun.desk

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = App.of(this).engine()

    // The engine belongs to the app and outlives this window.
    override fun shouldDestroyEngineWithHost() = false

    override fun onResume() {
        super.onResume()
        front = this
    }

    override fun onPause() {
        front = null
        super.onPause()
    }

    companion object {
        /** The window, while the person sees it. */
        var front: MainActivity? = null
    }
}
