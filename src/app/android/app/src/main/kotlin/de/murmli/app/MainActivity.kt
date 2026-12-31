package de.murmli.app

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// RevenueCat's paywall needs an activity that hosts fragments.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AccessibilityActionTimeoutChannel.register(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
        )
    }
}
