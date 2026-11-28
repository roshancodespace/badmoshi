package com.remotecoder.remote_coder

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var hidPlugin: HidBridgePlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        hidPlugin?.dispose()
        hidPlugin = HidBridgePlugin(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onDestroy() {
        hidPlugin?.dispose()
        hidPlugin = null
        super.onDestroy()
    }
}
