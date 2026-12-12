import 'package:app/app/ui_kit/hooks/use_restartable_delay.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('useRestartableDelay', () {
    late int elapsedCalls;
    late void Function() restart;

    setUp(() => elapsedCalls = 0);

    Future<void> pumpHook(WidgetTester tester) => tester.pumpWidget(
      HookBuilder(
        builder: (context) {
          restart = useRestartableDelay(
            const Duration(milliseconds: 1500),
            () => elapsedCalls++,
          );
          return const SizedBox();
        },
      ),
    );

    testWidgets('calls back once the duration after the last restart', (
      tester,
    ) async {
      await pumpHook(tester);

      restart();
      await tester.pump(const Duration(seconds: 1));
      restart();
      await tester.pump(const Duration(seconds: 1));

      expect(elapsedCalls, 0);

      await tester.pump(const Duration(milliseconds: 500));

      expect(elapsedCalls, 1);

      await tester.pump(const Duration(seconds: 2));

      expect(elapsedCalls, 1);
    });

    testWidgets('never calls back without a restart', (tester) async {
      await pumpHook(tester);

      await tester.pump(const Duration(seconds: 2));

      expect(elapsedCalls, 0);
    });

    testWidgets('never calls back after the widget is disposed', (
      tester,
    ) async {
      await pumpHook(tester);

      restart();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));

      expect(elapsedCalls, 0);
    });
  });
}
