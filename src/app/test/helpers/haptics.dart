import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Returns the growing list of feedback types the code under test plays,
/// such as `HapticFeedbackType.selectionClick`, and `HapticFeedback.vibrate`
/// for the framework's own vibration, which carries no type.
List<String> recordHaptics(WidgetTester tester) {
  final feedbackTypes = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        feedbackTypes.add(
          call.arguments as String? ?? 'HapticFeedback.vibrate',
        );
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return feedbackTypes;
}
