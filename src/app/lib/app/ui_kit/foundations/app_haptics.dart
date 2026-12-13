import 'package:flutter/services.dart';

abstract final class AppHaptics {
  static Future<void> selection() => HapticFeedback.selectionClick();

  static Future<void> confirmation() => HapticFeedback.lightImpact();

  static Future<void> threshold() => HapticFeedback.mediumImpact();

  static Future<void> success() => HapticFeedback.mediumImpact();

  static Future<void> error() => HapticFeedback.heavyImpact();
}
