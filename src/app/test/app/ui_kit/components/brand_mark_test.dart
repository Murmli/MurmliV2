import 'package:app/app/ui_kit/components/brand_mark.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/pump/pump_component.dart';

void main() {
  group('BrandMark', () {
    testWidgets('the screen reader reads the brand once through the wordmark', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const BrandMark(initial: 'M', wordmark: 'Murmli'),
      );

      expect(find.semantics.byLabel('M'), findsNothing);
      expect(find.semantics.byLabel('Murmli'), findsOneWidget);
      handle.dispose();
    });
  });
}
