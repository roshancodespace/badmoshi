package com.remotecoder.remote_coder

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugins.GeneratedPluginRegistrant

class RemoteCoderApp : Application() {
    companion object {
        const val ENGINE_ID = "remote_coder_main_engine"
    }

    var hidPlugin: HidBridgePlugin? = null
        private set

    fun ensureEngineInitialized(): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        val existing = cache.get(ENGINE_ID)
        if (existing != null) {
            if (hidPlugin == null) {
                hidPlugin = HidBridgePlugin(
                    applicationContext,
                    existing.dartExecutor.binaryMessenger,
                )
            }
            return existing
        }

        val engine = FlutterEngine(applicationContext)
        GeneratedPluginRegistrant.registerWith(engine)
        hidPlugin = HidBridgePlugin(
            applicationContext,
            engine.dartExecutor.binaryMessenger,
        )
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }
}

