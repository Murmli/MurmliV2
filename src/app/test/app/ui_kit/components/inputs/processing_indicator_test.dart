import 'package:app/app/ui_kit/components/inputs/processing_indicator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _label = '„Milch“ wird verarbeitet';

void main() {
  group('ProcessingIndicator', () {
    testWidgets('screen readers hear its label once', (tester) async {
      final handle = tester.ensureSemantics();

      await pumpComponent(
        tester,
        const ProcessingIndicator(semanticsLabel: _label),
      );

      expect(find.semantics.byLabel(_label), findsOneWidget);
      handle.dispose();
    });

    testWidgets('it keeps turning beyond one turn', (tester) async {
      await pumpComponent(
        tester,
        const ProcessingIndicator(semanticsLabel: _label),
      );

      await tester.pump(const Duration(seconds: 2));

      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('it stands still under reduced motion', (tester) async {
      disableAnimations(tester);

      await pumpComponent(
        tester,
        const ProcessingIndicator(semanticsLabel: _label),
      );
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('it stops turning once reduced motion is switched on', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        const ProcessingIndicator(semanticsLabel: _label),
      );
      await tester.pump(const Duration(milliseconds: 600));

      disableAnimations(tester);
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
