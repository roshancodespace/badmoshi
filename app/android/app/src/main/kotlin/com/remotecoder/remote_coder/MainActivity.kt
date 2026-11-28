package com.remotecoder.remote_coder

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        (application as RemoteCoderApp).ensureEngineInitialized()
        super.onCreate(savedInstanceState)
        (application as RemoteCoderApp).hidPlugin?.attachActivity(this)
    }

    override fun getCachedEngineId(): String = RemoteCoderApp.ENGINE_ID

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onDestroy() {
        val app = application as RemoteCoderApp
        app.hidPlugin?.detachActivity(this)
        if (isFinishing && !HidKeepAliveService.isRunning) {
            app.hidPlugin?.releaseWhenIdle()
        }
        super.onDestroy()
    }
}
