package de.murmli.app

import android.os.Build
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerAccessibility(flutterEngine)
    }

    private fun registerAccessibility(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "de.murmli.app/accessibility",
        ).setMethodCallHandler { call, result ->
            if (call.method != "actionTimeout") {
                result.notImplemented()
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                result.success(
                    getSystemService(AccessibilityManager::class.java)
                        .getRecommendedTimeoutMillis(
                            0,
                            AccessibilityManager.FLAG_CONTENT_TEXT or
                                AccessibilityManager.FLAG_CONTENT_CONTROLS,
                        ),
                )
            } else {
                result.success(null)
            }
        }
    }
}
