import 'package:app/app/ui_kit/components/navigation/subpage_header.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SubpageHeader', () {
    testWidgets('tapping the back button calls onBack once', (tester) async {
      var backCount = 0;
      await pumpComponent(
        tester,
        SubpageHeader(
          title: 'Einstellungen',
          backTooltip: 'Zurück',
          onBack: () => backCount++,
        ),
      );

      await tester.tap(find.byTooltip('Zurück'));
      await tester.pump();

      expect(backCount, 1);
    });

    testWidgets('the title is announced as a header', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        SubpageHeader(
          title: 'Einstellungen',
          backTooltip: 'Zurück',
          onBack: () {},
        ),
      );

      expect(
        tester.getSemantics(find.text('Einstellungen')),
        isSemantics(label: 'Einstellungen', isHeader: true),
      );
      semanticsHandle.dispose();
    });
  });
}
