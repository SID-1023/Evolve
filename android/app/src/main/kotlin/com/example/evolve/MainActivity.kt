package com.example.evolve

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "evolve/back4app_dev_config",
        ).setMethodCallHandler { call, result ->
            if (call.method != "read") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            try {
                val config = assets.open("back4app.dev.json")
                    .bufferedReader(Charsets.UTF_8)
                    .use { it.readText() }
                result.success(config)
            } catch (error: Exception) {
                result.error(
                    "BACK4APP_CONFIG_UNAVAILABLE",
                    "The local Back4App debug config is unavailable.",
                    null,
                )
            }
        }
    }
}
