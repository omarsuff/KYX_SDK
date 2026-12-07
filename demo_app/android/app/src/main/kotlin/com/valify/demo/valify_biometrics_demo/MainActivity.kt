package com.valify.demo.valify_biometrics_demo

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    private var vidvAuthPlugin: VidvAuthPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        vidvAuthPlugin = VidvAuthPlugin.register(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        vidvAuthPlugin?.detach()
        vidvAuthPlugin = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}