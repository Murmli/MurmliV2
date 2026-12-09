import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/features/home/home_page.dart';
import 'package:app/app/features/home/home_tab.dart';
import 'package:app/app/features/home/tabs/calories_page.dart';
import 'package:app/app/features/home/tabs/shopping_list_page.dart';
import 'package:app/app/features/home/tabs/tab_placeholder.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_screen_view.dart';
import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump/pump_app.dart';
import '../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final home = AppLocale.de.buildSync().home;
  final translations = home.tabs;

  group('HomePage', () {
    testWidgets('tapping a navigation bar tab shows that tab with its header', (
      tester,
    ) async {
      await pumpApp(tester, signedInAccount: const Account(id: 'account'));

      await tester.tap(find.text(translations.shoppingList.label));
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingListPage), findsOneWidget);
      expect(find.text(translations.shoppingList.title), findsWidgets);
      expect(find.text(translations.chat.title), findsNothing);
    });

    testWidgets('a tab shows its title and the settings button in the header', (
      tester,
    ) async {
      await pumpApp(tester, signedInAccount: const Account(id: 'account'));

      await tester.tap(find.text(translations.recipes.label));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(HomeHeader),
          matching: find.text(translations.recipes.title),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip(home.settingsTooltip), findsOneWidget);
    });

    testWidgets('the shopping list tab shows the list below the header', (
      tester,
    ) async {
      await pumpApp(tester, signedInAccount: const Account(id: 'account'));

      await tester.tap(find.text(translations.shoppingList.label));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(ShoppingListPage),
          matching: find.byType(ShoppingListScreenView),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ShoppingListPage),
          matching: find.byType(TabPlaceholder),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(HomeHeader),
          matching: find.text(translations.shoppingList.title),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'the calories tab in a debug build of the local flavor shows only the coming soon placeholder',
      (tester) async {
        await pumpApp(
          tester,
          signedInAccount: const Account(id: 'account'),
          flavor: Flavor.local,
        );

        await tester.tap(find.text(translations.calories.label));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(CaloriesPage),
            matching: find.byType(TabPlaceholder),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(CaloriesPage),
            matching: find.byType(OutlinedButton),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'every tab shows its button at the far right, the options button in the tab Liste and the settings button elsewhere',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester, signedInAccount: const Account(id: 'account'));
        final appTranslations = AppLocale.de.buildSync();
        final optionsTooltip = appTranslations.shoppingList.menu.tooltip;
        final screenWidth = tester.getSize(find.byType(HomePage)).width;

        for (final tab in HomeTab.values) {
          await tester.tap(find.bySemanticsLabel(tab.label(appTranslations)));
          await tester.pumpAndSettle();

          final isShoppingList = tab == HomeTab.shoppingList;
          final button = find.ancestor(
            of: find.byTooltip(
              isShoppingList ? optionsTooltip : home.settingsTooltip,
            ),
            matching: find.byType(
              isShoppingList ? RoundIconButton : IconButton,
            ),
          );
          expect(
            tester.getTopRight(button).dx,
            screenWidth - AppSpacing.space8,
            reason: tab.name,
          );
          expect(
            find.byTooltip(home.settingsTooltip),
            isShoppingList ? findsNothing : findsOneWidget,
            reason: tab.name,
          );
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'the header scrolls with the list only in the tab Liste, where it sits in the list',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );
        final appTranslations = AppLocale.de.buildSync();

        for (final tab in HomeTab.values) {
          await tester.tap(find.bySemanticsLabel(tab.label(appTranslations)));
          await tester.pumpAndSettle();

          expect(
            find.ancestor(
              of: find.byType(HomeHeader),
              matching: find.byType(Scrollable),
            ),
            tab == HomeTab.shoppingList ? findsOneWidget : findsNothing,
            reason: tab.name,
          );
        }
        semantics.dispose();
      },
    );

    testWidgets(
      'the header of the tab Liste starts where the one of another tab starts, with the same width and the background of the scaffold',
      (tester) async {
        await openShoppingListTabWithItems(
          tester,
          openNames: ['Joghurt'],
          checkedNames: [],
        );
        final appTranslations = AppLocale.de.buildSync();
        final background = Theme.of(tester.element(find.byType(Scaffold).first))
            .scaffoldBackgroundColor;
        final header = find.byType(ScreenHeader);

        Color materialColorAbove(Finder finder) => tester
            .widget<Material>(
              find.ancestor(of: finder, matching: find.byType(Material)).first,
            )
            .color!;

        final shoppingListTopLeft = tester.getTopLeft(header);
        final shoppingListWidth = tester.getSize(header).width;
        expect(materialColorAbove(header), background);

        await tester.tap(find.text(appTranslations.home.tabs.recipes.label));
        await tester.pumpAndSettle();

        expect(tester.getTopLeft(header), shoppingListTopLeft);
        expect(tester.getSize(header).width, shoppingListWidth);
        expect(materialColorAbove(header), background);
      },
    );

    testWidgets(
      'activating a navigation bar tab through the screen reader shows that tab',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester, signedInAccount: const Account(id: 'account'));

        tester.semantics.tap(
          find.semantics.byLabel(translations.shoppingList.label),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ShoppingListPage), findsOneWidget);
        semantics.dispose();
      },
    );
  });
}
