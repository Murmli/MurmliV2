import 'package:flutter/services.dart';

abstract final class AppHaptics {
  /// Mirrors the app's switch "Vibration"; only `HapticsEnabled` sets it,
  /// because the kit cannot read preferences.
  static bool enabled = true;

  static Future<void> selection() => _play(HapticFeedback.selectionClick);

  static Future<void> confirmation() => _play(HapticFeedback.lightImpact);

  static Future<void> threshold() => _play(HapticFeedback.mediumImpact);

  static Future<void> success() => _play(HapticFeedback.mediumImpact);

  static Future<void> error() => _play(HapticFeedback.heavyImpact);

  static Future<void> _play(Future<void> Function() feedback) async {
    if (enabled) {
      await feedback();
    }
  }
}
