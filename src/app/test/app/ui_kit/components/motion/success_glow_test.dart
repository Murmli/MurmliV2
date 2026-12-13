import 'package:app/app/ui_kit/components/motion/success_glow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _halfGlow = Duration(milliseconds: 300);

Future<void> _pumpGlow(WidgetTester tester, {required bool isActive}) =>
    pumpComponent(
      tester,
      Center(
        child: SuccessGlow(
          isActive: isActive,
          child: const SizedBox(width: 60, height: 24),
        ),
      ),
    );

bool _isGlowing(WidgetTester tester) {
  final decoration =
      tester
              .widget<DecoratedBox>(
                find.descendant(
                  of: find.byType(SuccessGlow),
                  matching: find.byType(DecoratedBox),
                ),
              )
              .decoration
          as ShapeDecoration;
  return decoration.shadows?.isNotEmpty ?? false;
}

void main() {
  group('SuccessGlow', () {
    testWidgets('turning active glows once and fades out again', (
      tester,
    ) async {
      await _pumpGlow(tester, isActive: false);

      await _pumpGlow(tester, isActive: true);
      await tester.pump(_halfGlow);

      expect(_isGlowing(tester), isTrue);

      await tester.pumpAndSettle();

      expect(_isGlowing(tester), isFalse);
    });

    testWidgets('being active from the start does not glow', (tester) async {
      await _pumpGlow(tester, isActive: true);
      await tester.pump(_halfGlow);

      expect(_isGlowing(tester), isFalse);
    });

    testWidgets('under reduced motion turning active does not glow', (
      tester,
    ) async {
      disableAnimations(tester);
      await _pumpGlow(tester, isActive: false);

      await _pumpGlow(tester, isActive: true);
      await tester.pump(_halfGlow);

      expect(_isGlowing(tester), isFalse);
    });
  });
}
