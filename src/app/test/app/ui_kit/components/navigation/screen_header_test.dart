import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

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

      expect(find.byIcon(Symbols.keyboard_arrow_down_rounded), findsNothing);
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

      expect(find.byIcon(Symbols.keyboard_arrow_down_rounded), findsOneWidget);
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

    testWidgets(
      'long pressing the title calls onTitleLongPress, not onTitleTap',
      (tester) async {
        var tapCount = 0;
        var longPressCount = 0;
        await pumpComponent(
          tester,
          ScreenHeader(
            title: 'Einkaufsliste',
            onTitleTap: () => tapCount++,
            titleTapHint: 'Liste wechseln',
            onTitleLongPress: () => longPressCount++,
            titleLongPressLabel: 'Umbenennen',
          ),
        );

        await tester.longPress(find.text('Einkaufsliste'));
        await tester.pump();

        expect((tapCount, longPressCount), (0, 1));
      },
    );

    testWidgets('screen readers reach the long press as a named action', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      var longPressCount = 0;
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste',
          onTitleTap: () {},
          titleTapHint: 'Liste wechseln',
          onTitleLongPress: () => longPressCount++,
          titleLongPressLabel: 'Umbenennen',
        ),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Einkaufsliste')),
        isSemantics(
          label: 'Einkaufsliste',
          isButton: true,
          customActions: [const CustomSemanticsAction(label: 'Umbenennen')],
        ),
      );
      tester.semantics.customAction(
        find.semantics.byLabel('Einkaufsliste'),
        const CustomSemanticsAction(label: 'Umbenennen'),
      );
      expect(longPressCount, 1);
      semanticsHandle.dispose();
    });
  });
}
