import 'package:app/app/ui_kit/components/motion/countdown_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

void main() {
  late int expiredCount;

  setUp(() => expiredCount = 0);

  Future<void> pumpCountdown(WidgetTester tester, Duration remaining) =>
      pumpComponent(
        tester,
        CountdownBuilder(
          remaining: remaining,
          onExpired: () => expiredCount++,
          builder: (_, remaining) => Text('${remaining.inSeconds} left'),
        ),
      );

  testWidgets('counts down in whole seconds and expires once, also while '
      'animations are disabled', (tester) async {
    disableAnimations(tester);
    await pumpCountdown(tester, const Duration(milliseconds: 2500));
    expect(find.text('3 left'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 left'), findsOneWidget);
    expect(expiredCount, 0);
    await tester.pump(const Duration(milliseconds: 1500));

    expect(find.text('0 left'), findsOneWidget);
    expect(expiredCount, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('another remaining time starts it again, also after the end', (
    tester,
  ) async {
    await pumpCountdown(tester, const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(expiredCount, 1);

    await pumpCountdown(tester, const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('2 left'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));

    expect(expiredCount, 2);
  });
}
