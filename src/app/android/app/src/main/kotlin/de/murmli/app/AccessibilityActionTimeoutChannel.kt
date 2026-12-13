package de.murmli.app

import android.content.Context
import android.os.Build
import android.view.accessibility.AccessibilityManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal object AccessibilityActionTimeoutChannel {
    private const val NAME = "de.murmli.app/accessibility"

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler { call, result ->
            if (call.method != "actionTimeout") {
                result.notImplemented()
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                result.success(
                    context.getSystemService(AccessibilityManager::class.java)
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
