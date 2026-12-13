import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('InlineNotice', () {
    testWidgets('title and message form one node without a live region', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const InlineNotice(
          icon: Symbols.check_circle_rounded,
          title: 'Alles erledigt',
          message: 'Du hast alle Artikel abgehakt.',
        ),
      );

      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byType(InlineNotice),
            matching: find.byType(MergeSemantics),
          ),
        ),
        isSemantics(
          label: 'Alles erledigt\nDu hast alle Artikel abgehakt.',
          isLiveRegion: false,
        ),
      );
      handle.dispose();
    });

    testWidgets(
      'a live region notice announces title and message as one node',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpComponent(
          tester,
          const InlineNotice(
            icon: Symbols.info_rounded,
            title: 'Die Liste steht nicht mehr zur Verfügung.',
            message: 'Betroffene Liste: „Grillabend“',
            tone: InlineNoticeTone.info,
            isLiveRegion: true,
          ),
        );

        expect(
          tester.getSemantics(
            find.descendant(
              of: find.byType(InlineNotice),
              matching: find.byType(MergeSemantics),
            ),
          ),
          isSemantics(
            label: 'Die Liste steht nicht mehr zur Verfügung.\nBetroffene Liste: „Grillabend“',
            isLiveRegion: true,
          ),
        );
        handle.dispose();
      },
    );

    testWidgets('an info notice without a live region announces nothing', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const InlineNotice(
          icon: Symbols.info_rounded,
          title: 'Hinweis',
          tone: InlineNoticeTone.info,
        ),
      );

      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byType(InlineNotice),
            matching: find.byType(MergeSemantics),
          ),
        ),
        isSemantics(label: 'Hinweis', isLiveRegion: false),
      );
      handle.dispose();
    });

    testWidgets('without a message only the title is shown', (tester) async {
      await pumpComponent(
        tester,
        const InlineNotice(
          icon: Symbols.check_circle_rounded,
          title: 'Alles erledigt',
        ),
      );

      expect(find.text('Alles erledigt'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('with loose height the notice is only as tall as its text', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        const Align(
          alignment: Alignment.topCenter,
          child: InlineNotice(
            icon: Symbols.check_circle_rounded,
            title: 'Alles erledigt',
            message: 'Du hast alle Artikel abgehakt.',
          ),
        ),
      );

      expect(tester.getSize(find.byType(InlineNotice)).height, lessThan(200));
    });

    testWidgets('the action is its own button outside the merged text and '
        'calls onAction', (tester) async {
      final handle = tester.ensureSemantics();
      var actionCalls = 0;
      await pumpComponent(
        tester,
        InlineNotice(
          icon: Symbols.check_circle_rounded,
          title: 'Alles erledigt',
          message: 'Du hast alle Artikel abgehakt.',
          actionLabel: 'Abgehakte entfernen',
          onAction: () => actionCalls++,
        ),
      );

      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byType(InlineNotice),
            matching: find.byType(MergeSemantics),
          ),
        ),
        isSemantics(label: 'Alles erledigt\nDu hast alle Artikel abgehakt.'),
      );
      await tester.tap(find.bySemanticsLabel('Abgehakte entfernen'));

      expect(actionCalls, 1);
      handle.dispose();
    });
  });
}
