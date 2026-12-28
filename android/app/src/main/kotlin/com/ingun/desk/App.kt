package com.ingun.desk

import android.app.Application
import android.content.Context
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** Keeps the app's Dart side, and with it a connection, while its window is closed and opened again. */
class App : Application() {
    private var engine: FlutterEngine? = null
    lateinit var channel: MethodChannel
        private set

    fun engine(): FlutterEngine = engine ?: FlutterEngine(this).also {
        engine = it
        channel = MethodChannel(it.dartExecutor.binaryMessenger, "ingun/native")
        channel.setMethodCallHandler(Calls(this))
        val loader = FlutterInjector.instance().flutterLoader()
        it.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "main"))
    }

    companion object {
        fun of(c: Context) = c.applicationContext as App
    }
}
