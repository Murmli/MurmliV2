import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('ScreenHeader', () {
    testWidgets('tapping a tappable title calls onTitleTap once', (
      tester,
    ) async {
      var tapCount = 0;
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste',
          onTitleTap: () => tapCount++,
          titleTapHint: 'Liste wechseln',
        ),
      );

      await tester.tap(find.text('Einkaufsliste'));
      await tester.pump();

      expect(tapCount, 1);
    });

    testWidgets('a header without onTitleTap shows no chevron and no button', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(tester, const ScreenHeader(title: 'Rezepte'));

      expect(find.byIcon(Icons.keyboard_arrow_down), findsNothing);
      expect(
        tester.getSemantics(find.text('Rezepte')),
        isSemantics(label: 'Rezepte', isButton: false),
      );
      semanticsHandle.dispose();
    });

    testWidgets('a title without onTitleTap is announced as a header', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(tester, const ScreenHeader(title: 'Rezepte'));

      expect(
        tester.getSemantics(find.text('Rezepte')),
        isSemantics(label: 'Rezepte', isHeader: true),
      );
      semanticsHandle.dispose();
    });

    testWidgets('a tappable title is announced as one button with its hint', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste',
          onTitleTap: () {},
          titleTapHint: 'Liste wechseln',
        ),
      );

      expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Einkaufsliste')),
        isSemantics(
          label: 'Einkaufsliste',
          hint: 'Liste wechseln',
          isButton: true,
        ),
      );
      semanticsHandle.dispose();
    });
  });
}
