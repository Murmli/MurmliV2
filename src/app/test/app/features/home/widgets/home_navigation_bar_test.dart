import 'package:app/app/features/shopping_list/views/screen/shopping_list_opened_view.dart';
import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/reduced_motion.dart';
import '../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final tabs = AppLocale.de.buildSync().home.tabs;
  final backToTopBadge = find.descendant(
    of: find.byType(FloatingNavigationBar),
    matching: find.byIcon(Symbols.arrow_upward_rounded),
  );

  ScrollPosition listPosition(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(ShoppingListOpenedView),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  Future<void> openLongList(WidgetTester tester) =>
      openShoppingListTabWithItems(
        tester,
        openNames: [for (var index = 0; index < 40; index++) 'Artikel $index'],
        checkedNames: [],
      );

  Future<void> scrollListBy(WidgetTester tester, double distance) async {
    await tester.drag(
      find.byType(ShoppingListOpenedView),
      Offset(0, -distance),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  group('HomeNavigationBar', () {
    testWidgets(
      'tapping the selected tab Liste scrolls the opened list back to the top',
      (tester) async {
        await openLongList(tester);
        await scrollListBy(tester, 1200);
        expect(listPosition(tester).pixels, greaterThan(600));

        await tapTab(tester, tabs.shoppingList.label);

        expect(listPosition(tester).pixels, 0);
        expect(find.byType(TextField), findsOneWidget);
      },
    );

    testWidgets('with reduced motion the list jumps back to the top', (
      tester,
    ) async {
      disableAnimations(tester);
      await openLongList(tester);
      await scrollListBy(tester, 1200);

      await tester.tap(find.text(tabs.shoppingList.label));
      await tester.pump();

      expect(listPosition(tester).pixels, 0);
    });

    testWidgets(
      'the back to top badge appears past the threshold and disappears at the top',
      (tester) async {
        await openLongList(tester);

        await scrollListBy(tester, 400);

        expect(backToTopBadge, findsNothing);

        await scrollListBy(tester, 800);

        expect(backToTopBadge, findsOneWidget);

        await tapTab(tester, tabs.shoppingList.label);

        expect(backToTopBadge, findsNothing);
      },
    );

    testWidgets('selecting another tab leaves the list scrolled', (
      tester,
    ) async {
      await openLongList(tester);
      await scrollListBy(tester, 1200);
      final scrolledOffset = listPosition(tester).pixels;

      await tapTab(tester, tabs.recipes.label);

      expect(backToTopBadge, findsNothing);

      await tapTab(tester, tabs.shoppingList.label);

      expect(listPosition(tester).pixels, scrolledOffset);
      expect(backToTopBadge, findsOneWidget);
    });
  });
}
