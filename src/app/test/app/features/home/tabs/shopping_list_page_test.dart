import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/models/market_category.dart';
import 'package:app/app/features/shopping_list/models/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/shopping_list.dart';
import 'package:app/app/features/shopping_list/models/shopping_list_item.dart';
import 'package:app/app/features/shopping_list/providers/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/shopping_list_overview_provider.dart';
import 'package:app/app/features/shopping_list/providers/shopping_list_repository.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_checked_section_sliver.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_empty_state.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_entry_field.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_group_sliver.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_item_row.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_pending_entries.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_progress_counter.dart';
import 'package:app/app/features/shopping_list/widgets/shopping_list_sheet_entry.dart';
import 'package:app/i18n/strings.g.dart';

import '../../../../helpers/pump_app.dart';
import '../../../../helpers/shopping_list.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final categories = shoppingList.categories;
  final title = translations.home.tabs.shoppingList.title;

  const account = Account(id: 'account');

  Future<ProviderContainer> openShoppingListTabWith(
    WidgetTester tester, {
    required TestShoppingList? shoppingList,
    bool firstSyncCompleted = true,
    Map<String, Object> storedPreferences = const {},
    Clock? clock,
  }) async {
    final container = await pumpApp(
      tester,
      storedPreferences: storedPreferences,
      clock: clock,
      signedInAccount: account,
      firstSyncCompleted: firstSyncCompleted,
      shoppingList: shoppingList,
    );
    await tester.tap(find.text(translations.home.tabs.shoppingList.label));
    await tester.pumpAndSettle();
    return container;
  }

  Future<ProviderContainer> openShoppingListTab(
    WidgetTester tester, {
    required bool withSampleItems,
    Map<String, Object> storedPreferences = const {},
    Clock? clock,
  }) => openShoppingListTabWith(
    tester,
    shoppingList: TestShoppingList(
      items: withSampleItems ? sampleShoppingListItems : const [],
    ),
    storedPreferences: storedPreferences,
    clock: clock,
  );

  // Each write gets its own runAsync: drift re-runs the page's queries in the
  // fake zone, and a further write in the same runAsync would wait for them.
  Future<T> write<T>(
    WidgetTester tester,
    ProviderContainer container,
    Future<T> Function(ShoppingListRepository repository, ShoppingList list)
    operation,
  ) async {
    final list = container.read(currentShoppingListProvider).requireValue!;
    final result = await tester.runAsync(
      () => operation(container.read(shoppingListRepositoryProvider), list),
    );
    await tester.pumpAndSettle();
    return result as T;
  }

  Future<String> addItem(
    WidgetTester tester,
    ProviderContainer container,
    String name,
    MarketCategory category, {
    double? quantity,
    MeasurementUnit? unit,
  }) => write(
    tester,
    container,
    (repository, list) => repository.addItem(
      listId: list.id,
      name: name,
      category: category,
      quantity: quantity,
      unit: unit,
    ),
  );

  Future<void> check(
    WidgetTester tester,
    ProviderContainer container,
    String itemId,
  ) => write(
    tester,
    container,
    (repository, list) => repository.setChecked(itemId, checked: true),
  );

  Future<void> addMixedItems(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await addItem(tester, container, 'Joghurt', MarketCategory.dairy);
    await addItem(tester, container, 'Karotten', MarketCategory.vegetables);
    await addItem(tester, container, 'Saft', MarketCategory.beverages);
    await check(
      tester,
      container,
      await addItem(tester, container, 'Tiefkühlpizza', MarketCategory.frozen),
    );
  }

  // The entry field's own Scrollable lies inside the list, the list's comes first.
  final listScrollable = find
      .descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      )
      .first;

  double topOf(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  // The pinned header of a section clips itself to the part shown while the
  // section collapses or expands.
  double headerHeightIn(WidgetTester tester, Finder section) => tester
      .getSize(
        find.descendant(of: section, matching: find.byType(ClipRect)).first,
      )
      .height;

  Finder rowOf(String itemName) => find.ancestor(
    of: find.text(itemName),
    matching: find.byType(ShoppingListItemRow),
  );

  Finder inEntryField(Finder finder) => find.descendant(
    of: find.byType(ShoppingListEntryField),
    matching: finder,
  );

  Finder inCheckedSection(String itemName) => find.descendant(
    of: find.byType(ShoppingListCheckedSectionSliver),
    matching: find.text(itemName),
  );

  Finder inOpenGroups(String itemName) => find.descendant(
    of: find.byType(ShoppingListGroupSliver),
    matching: find.text(itemName),
  );

  List<ShoppingListItem> storedItems(ProviderContainer container) =>
      container.read(currentShoppingListProvider).requireValue!.items;

  Future<void> enterAndSubmit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
  }

  Future<void> finishParsing(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  // The stored toggle arrives in one frame, its animations start ticking in the next.
  Future<void> pumpIntoToggleAnimation(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  Finder inPendingEntries(String text) => find.descendant(
    of: find.byType(ShoppingListPendingEntries),
    matching: find.text(text),
  );

  ShoppingListItem storedItem(ProviderContainer container, String itemId) =>
      container
          .read(currentShoppingListProvider)
          .requireValue!
          .items
          .singleWhere((item) => item.id == itemId);

  final editor = shoppingList.editor;

  final itemMenu = shoppingList.item;

  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(BottomSheet), matching: finder);

  Future<void> openItemMenu(WidgetTester tester, String itemName) async {
    await tester.tap(find.text(itemName));
    await tester.pumpAndSettle();
  }

  Future<void> openEditor(WidgetTester tester, String itemName) async {
    await tester.longPress(find.text(itemName));
    await tester.pumpAndSettle();
  }

  Finder editorField(String label) => find.descendant(
    of: find
        .ancestor(
          of: inSheet(find.text(label)),
          matching: find.byType(MergeSemantics),
        )
        .first,
    matching: find.byType(TextField),
  );

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> chooseMenuEntry(WidgetTester tester, String entry) =>
      tapVisible(tester, find.widgetWithText(MenuItemButton, entry));

  Finder unitChip(MeasurementUnit unit) =>
      find.bySemanticsLabel(unit.label(translations));

  Future<void> chooseUnit(WidgetTester tester, MeasurementUnit unit) async {
    if (unitChip(unit).evaluate().isNotEmpty) {
      await tapVisible(tester, unitChip(unit));
      return;
    }
    await tapVisible(tester, inSheet(find.text(editor.moreUnits)));
    await chooseMenuEntry(tester, unit.label(translations));
  }

  Future<void> tapSave(WidgetTester tester) async {
    // Rebuilds the editor so the button's callback sees the entered text.
    await tester.pump();
    final saveButton = find.widgetWithText(FilledButton, editor.save);
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
  }

  group('ShoppingListPage', () {
    testWidgets(
      'groups the open items by category in the default order and lists checked items in the checked section',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );

        await addMixedItems(tester, container);

        expect(find.text(categories.frozen), findsNothing);
        expect(inCheckedSection('Tiefkühlpizza'), findsOneWidget);
        expect(
          topOf(tester, categories.vegetables),
          lessThan(topOf(tester, categories.dairy)),
        );
        expect(
          topOf(tester, categories.dairy),
          lessThan(topOf(tester, categories.beverages)),
        );
      },
    );

    testWidgets('follows a changed category order while the page is open', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addMixedItems(tester, container);

      await write(
        tester,
        container,
        (repository, list) => repository.setCategoryOrder([
          MarketCategory.beverages,
          ...MarketCategory.values.where(
            (category) => category != MarketCategory.beverages,
          ),
        ]),
      );

      expect(
        topOf(tester, categories.beverages),
        lessThan(topOf(tester, categories.vegetables)),
      );
    });

    testWidgets('shows quantity and unit of each item', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );

      await addItem(
        tester,
        container,
        'Milch',
        MarketCategory.dairy,
        quantity: 1.5,
        unit: MeasurementUnit.liter,
      );
      await addItem(
        tester,
        container,
        'Mehl',
        MarketCategory.bakingAndCooking,
        quantity: 500,
        unit: MeasurementUnit.gram,
      );
      await addItem(
        tester,
        container,
        'Zitronen',
        MarketCategory.fruits,
        quantity: 3,
      );
      await addItem(tester, container, 'Salz', MarketCategory.spices);

      expect(find.text('1,5 l'), findsOneWidget);
      expect(find.text('500 g'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(
        find.descendant(of: rowOf('Salz'), matching: find.byType(Text)),
        findsOneWidget,
      );
    });

    testWidgets(
      'shows the recipe of an item with one recipe and the recipe count of an item with several',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: true);

        expect(
          find.descendant(of: rowOf('Paprika'), matching: find.text('Gulasch')),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.text('Sauerrahm'),
          100,
          scrollable: listScrollable,
        );
        expect(
          find.descendant(
            of: rowOf('Sauerrahm'),
            matching: find.text(shoppingList.recipeCount(count: 2)),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('without items shows the empty state', (tester) async {
      await openShoppingListTab(tester, withSampleItems: false);

      expect(find.text(shoppingList.empty.title), findsOneWidget);
      expect(find.byType(ShoppingListGroupSliver), findsNothing);
    });

    testWidgets(
      'without items shows the title, the entry field and the empty state but no progress',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: false);

        expect(find.byType(ShoppingListProgressCounter), findsNothing);
        expect(find.text(title), findsOneWidget);
        expect(find.byType(ShoppingListEntryField), findsOneWidget);
        expect(find.byType(ShoppingListEmptyState), findsOneWidget);
      },
    );

    testWidgets(
      'hides the header while scrolling down, keeps the entry field and shows the header again when scrolling back',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: true);
        final scrollView = find.byType(CustomScrollView);

        await tester.drag(scrollView, const Offset(0, -300));
        await tester.pumpAndSettle();

        expect(find.text(title).hitTestable(), findsNothing);
        expect(find.byType(TextField).hitTestable(), findsOneWidget);

        await tester.drag(scrollView, const Offset(0, 60));
        await tester.pumpAndSettle();

        expect(find.text(title).hitTestable(), findsOneWidget);
        expect(find.byType(TextField).hitTestable(), findsOneWidget);
      },
    );

    testWidgets('pins the category header below the entry field', (
      tester,
    ) async {
      await openShoppingListTab(tester, withSampleItems: true);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -80));
      await tester.pumpAndSettle();

      expect(
        topOf(tester, categories.vegetables),
        greaterThanOrEqualTo(
          tester.getBottomLeft(find.byType(ShoppingListEntryField)).dy - 1,
        ),
      );
    });

    testWidgets(
      'with only checked items shows the all checked hint instead of the empty state',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );

        await check(
          tester,
          container,
          await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
        );

        expect(find.text(shoppingList.allChecked.title), findsOneWidget);
        expect(find.text(shoppingList.empty.title), findsNothing);
        expect(inCheckedSection('Kaffee'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping the tile of an open item checks it and moves it to the checked section',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Butter',
          MarketCategory.dairy,
        );
        await addItem(tester, container, 'Brot', MarketCategory.bakery);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Butter')),
        );
        await tester.pumpAndSettle();

        expect(inCheckedSection('Butter'), findsOneWidget);
        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );
        expect(find.text('1 / 2'), findsOneWidget);
        expect(storedItem(container, itemId).checked, isTrue);
        expect(find.text(shoppingList.item.delete), findsNothing);
      },
    );

    testWidgets(
      'tapping the tile of a checked item reopens it in its category group',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Brot', MarketCategory.bakery);
        final itemId = await addItem(
          tester,
          container,
          'Butter',
          MarketCategory.dairy,
        );
        await check(tester, container, itemId);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Butter')),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(ShoppingListGroupSliver),
            matching: find.text('Butter'),
          ),
          findsOneWidget,
        );
        expect(find.byType(ShoppingListCheckedSectionSliver), findsNothing);
        expect(storedItem(container, itemId).checked, isFalse);
      },
    );

    testWidgets(
      'tapping the tile of an open item stores it as checked and shows it in both sections until the old row has disappeared',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Butter',
          MarketCategory.dairy,
        );

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Butter')),
        );
        await tester.pump();

        expect(storedItem(container, itemId).checked, isTrue);

        await pumpIntoToggleAnimation(tester);

        expect(inOpenGroups('Butter'), findsOneWidget);
        expect(inCheckedSection('Butter'), findsOneWidget);

        await tester.pumpAndSettle();

        expect(inOpenGroups('Butter'), findsNothing);
        expect(inCheckedSection('Butter'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping the tile of a checked item stores it as open and shows it in both sections until the old row has disappeared',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Butter',
          MarketCategory.dairy,
        );
        await check(tester, container, itemId);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Butter')),
        );
        await tester.pump();

        expect(storedItem(container, itemId).checked, isFalse);

        await pumpIntoToggleAnimation(tester);

        expect(inOpenGroups('Butter'), findsOneWidget);
        expect(inCheckedSection('Butter'), findsOneWidget);

        await tester.pumpAndSettle();

        expect(inOpenGroups('Butter'), findsOneWidget);
        expect(inCheckedSection('Butter'), findsNothing);
      },
    );

    testWidgets(
      'checking the only item of a category collapses its group gradually and moves the groups below along',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Milch', MarketCategory.dairy);
        await addItem(tester, container, 'Saft', MarketCategory.beverages);
        final dairyGroup = find.ancestor(
          of: find.text(categories.dairy, skipOffstage: false),
          matching: find.byType(ShoppingListGroupSliver),
        );
        final headerHeightBefore = headerHeightIn(tester, dairyGroup);
        final beveragesTopBefore = topOf(tester, categories.beverages);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Milch')),
        );
        await tester.pump();
        await pumpIntoToggleAnimation(tester);
        await tester.pump(const Duration(milliseconds: 50));
        final headerHeightMidway = headerHeightIn(tester, dairyGroup);
        final beveragesTopMidway = topOf(tester, categories.beverages);
        await tester.pumpAndSettle();
        final beveragesTopAfter = topOf(tester, categories.beverages);

        expect(headerHeightMidway, inExclusiveRange(0, headerHeightBefore));
        expect(
          beveragesTopMidway,
          inExclusiveRange(beveragesTopAfter, beveragesTopBefore),
        );
        expect(dairyGroup, findsNothing);
      },
    );

    testWidgets(
      'reopening the only checked item collapses the checked section gradually',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Saft', MarketCategory.beverages);
        await check(
          tester,
          container,
          await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
        );
        final checkedSection = find.byType(
          ShoppingListCheckedSectionSliver,
          skipOffstage: false,
        );
        final headerHeightBefore = headerHeightIn(tester, checkedSection);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Kaffee')),
        );
        await tester.pump();
        await pumpIntoToggleAnimation(tester);
        await tester.pump(const Duration(milliseconds: 50));
        final headerHeightMidway = headerHeightIn(tester, checkedSection);
        await tester.pumpAndSettle();

        expect(headerHeightMidway, inExclusiveRange(0, headerHeightBefore));
        expect(checkedSection, findsNothing);
      },
    );

    testWidgets(
      'collapsing the checked section while its only item is reopened removes the section',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Saft', MarketCategory.beverages);
        await check(
          tester,
          container,
          await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
        );
        final checkedSection = find.byType(
          ShoppingListCheckedSectionSliver,
          skipOffstage: false,
        );

        await tester.tap(
          find.bySemanticsLabel(shoppingList.uncheckItem(name: 'Kaffee')),
        );
        await tester.pump();
        await tester.pump();
        await tester.tap(
          find
              .descendant(of: checkedSection, matching: find.byType(InkWell))
              .first,
        );
        await tester.pumpAndSettle();

        expect(checkedSection, findsNothing);
      },
    );

    testWidgets(
      'checking the first item shows the checked section with the item',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Milch', MarketCategory.dairy);
        await addItem(tester, container, 'Karotten', MarketCategory.vegetables);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Milch')),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );
        expect(inCheckedSection('Milch'), findsOneWidget);
      },
    );

    testWidgets(
      'while the old row of a checked item disappears the counts include only the stored items',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Butter', MarketCategory.dairy);
        await addItem(tester, container, 'Käse', MarketCategory.dairy);

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Butter')),
        );
        await tester.pump();
        await pumpIntoToggleAnimation(tester);

        expect(inEntryField(find.text('1 / 2')), findsOneWidget);
        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ShoppingListGroupSliver),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'with reduced motion tapping the tile moves the item to the checked section at once',
      (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Butter',
          MarketCategory.dairy,
        );

        await tester.tap(
          find.bySemanticsLabel(shoppingList.checkItem(name: 'Butter')),
        );
        await tester.pump();

        expect(storedItem(container, itemId).checked, isTrue);
        expect(inOpenGroups('Butter'), findsNothing);
        expect(inCheckedSection('Butter'), findsOneWidget);
      },
    );

    testWidgets(
      'checking an item through the screen reader stores it as checked',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Butter',
          MarketCategory.dairy,
        );

        tester.semantics.tap(
          find.semantics.byLabel(shoppingList.checkItem(name: 'Butter')),
        );
        await tester.pumpAndSettle();

        expect(storedItem(container, itemId).checked, isTrue);
        semantics.dispose();
      },
    );

    testWidgets('lists the last checked item first in the checked section', (
      tester,
    ) async {
      var now = DateTime.utc(2026, 11, 28, 10);
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
        clock: Clock(() => now),
      );
      await addItem(tester, container, 'Butter', MarketCategory.dairy);
      await addItem(tester, container, 'Brot', MarketCategory.bakery);

      await tester.tap(
        find.bySemanticsLabel(shoppingList.checkItem(name: 'Butter')),
      );
      await tester.pumpAndSettle();
      now = now.add(const Duration(seconds: 1));
      await tester.tap(
        find.bySemanticsLabel(shoppingList.checkItem(name: 'Brot')),
      );
      await tester.pumpAndSettle();

      expect(topOf(tester, 'Brot'), lessThan(topOf(tester, 'Butter')));
    });

    testWidgets(
      'tapping the checked section header collapses and expands the section',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await check(
          tester,
          container,
          await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
        );
        final header = find.text(shoppingList.checkedSection(count: 1));

        await tester.tap(header);
        await tester.pumpAndSettle();
        expect(find.text('Kaffee'), findsNothing);

        await tester.tap(header);
        await tester.pumpAndSettle();
        expect(find.text('Kaffee'), findsOneWidget);
      },
    );

    testWidgets('collapsing the checked section stores the collapsed state', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await check(
        tester,
        container,
        await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
      );

      await tester.tap(find.text(shoppingList.checkedSection(count: 1)));
      await tester.pumpAndSettle();

      expect(
        container
            .read(sharedPreferencesProvider)
            .getBool(PreferenceKeys.shoppingListCheckedExpanded),
        isFalse,
      );
    });

    testWidgets(
      'with a stored collapsed state keeps the checked section collapsed',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
          storedPreferences: {
            PreferenceKeys.shoppingListCheckedExpanded: false,
          },
        );

        await check(
          tester,
          container,
          await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
        );

        expect(
          find.text(shoppingList.checkedSection(count: 1)),
          findsOneWidget,
        );
        expect(find.text('Kaffee'), findsNothing);
      },
    );

    testWidgets(
      'shows the progress as a counter in the entry field and announces it in words',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: true);

        expect(inEntryField(find.text('2 / 16')), findsOneWidget);
        expect(
          find.bySemanticsLabel(shoppingList.progress(checked: 2, total: 16)),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'hides the progress while text is entered and shows it again after submitting',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: true);

        await tester.enterText(find.byType(TextField), 'Milch');
        await tester.pumpAndSettle();

        expect(
          find.semantics.byLabel(shoppingList.progress(checked: 2, total: 16)),
          findsNothing,
        );
        expect(find.text('2 / 16').hitTestable(), findsNothing);

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await finishParsing(tester);

        expect(
          find.semantics.byLabel(shoppingList.progress(checked: 2, total: 17)),
          findsOne,
        );
        expect(inEntryField(find.text('2 / 17')).hitTestable(), findsOneWidget);
      },
    );

    testWidgets(
      'with large text shows the progress without spaces around the slash',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await openShoppingListTab(tester, withSampleItems: true);

        expect(inEntryField(find.text('2/16')), findsOneWidget);
      },
    );

    testWidgets('updates the progress when an item is checked', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: true,
      );
      expect(find.text('2 / 16'), findsOneWidget);

      final list = container.read(currentShoppingListProvider).requireValue!;
      await check(
        tester,
        container,
        list.items.firstWhere((item) => !item.checked).id,
      );

      expect(find.text('3 / 16'), findsOneWidget);
    });
    testWidgets(
      'submitting free text shows it as pending with the sorting hint and then adds the parsed item to its category',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: false);

        await enterAndSubmit(tester, '2 Liter Milch');

        expect(inPendingEntries('2 Liter Milch'), findsOneWidget);
        expect(inPendingEntries(shoppingList.entry.sorting), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
        expect(find.text(shoppingList.empty.title), findsNothing);

        await finishParsing(tester);

        expect(
          find.descendant(of: rowOf('Milch'), matching: find.text('2 l')),
          findsOneWidget,
        );
        expect(find.text(categories.dairy), findsOneWidget);
        expect(find.byType(ShoppingListPendingEntries), findsNothing);
      },
    );

    testWidgets('free text with several items adds each to its category', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );

      await enterAndSubmit(tester, 'Bananen, Brot und Tomaten');
      await finishParsing(tester);

      expect(find.text(categories.fruits), findsOneWidget);
      expect(find.text(categories.bakery), findsOneWidget);
      expect(find.text(categories.vegetables), findsOneWidget);
      expect(
        storedItems(container).map((item) => item.name),
        unorderedEquals(['Bananen', 'Brot', 'Tomaten']),
      );
    });

    testWidgets(
      'unknown free text adds one item named after the text under miscellaneous',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );

        await enterAndSubmit(tester, 'Käse und Wurst');
        await finishParsing(tester);

        expect(storedItems(container).map((item) => item.name), [
          'Käse und Wurst',
        ]);
        expect(find.text(categories.miscellaneous), findsOneWidget);
      },
    );

    testWidgets('submitting only spaces adds nothing', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );

      await enterAndSubmit(tester, '   ');

      expect(find.byType(ShoppingListPendingEntries), findsNothing);
      await finishParsing(tester);
      expect(storedItems(container), isEmpty);
      expect(find.text(shoppingList.empty.title), findsOneWidget);
    });

    testWidgets(
      'a second submission before the first is parsed keeps both pending and adds both',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );

        await enterAndSubmit(tester, '2 Liter Milch');
        await tester.pump(const Duration(milliseconds: 300));
        await enterAndSubmit(tester, '500g Hackfleisch');

        expect(inPendingEntries('2 Liter Milch'), findsOneWidget);
        expect(inPendingEntries('500g Hackfleisch'), findsOneWidget);

        await finishParsing(tester);

        expect(
          storedItems(container).map((item) => item.name),
          unorderedEquals(['Milch', 'Hackfleisch']),
        );
      },
    );

    testWidgets('keeps the keyboard open after submitting', (tester) async {
      await openShoppingListTab(tester, withSampleItems: false);

      await tester.tap(find.byType(TextField));
      await enterAndSubmit(tester, '2 Liter Milch');
      await finishParsing(tester);

      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('tapping the send button adds the entered item', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );

      await tester.enterText(find.byType(TextField), '500g Hackfleisch');
      await tester.pump();
      expect(
        tester.getSemantics(find.bySemanticsLabel(shoppingList.entry.add)),
        isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
      );
      await tester.tap(find.bySemanticsLabel(shoppingList.entry.add));
      await finishParsing(tester);

      expect(storedItems(container).map((item) => item.name), ['Hackfleisch']);
    });

    testWidgets('disables the send button while the field holds only spaces', (
      tester,
    ) async {
      await openShoppingListTab(tester, withSampleItems: false);

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();

      expect(
        tester.getSemantics(find.bySemanticsLabel(shoppingList.entry.add)),
        isSemantics(isEnabled: false, hasTapAction: false),
      );
    });

    testWidgets('tapping the paperclip changes nothing', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await tester.enterText(find.byType(TextField), '2 Liter Milch');
      await tester.pump();

      await tester.tap(find.bySemanticsLabel(shoppingList.entry.attach));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.bySemanticsLabel(shoppingList.entry.attach)),
        isSemantics(isEnabled: false, hasTapAction: false),
      );
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ShoppingListPendingEntries), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '2 Liter Milch',
      );
      expect(storedItems(container), isEmpty);
    });
    testWidgets(
      'keeps the header of a category on top while scrolling through its items until the next category pushes it away',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: true,
        );
        final groups = container.read(shoppingListOverviewProvider)!.groups;
        final firstHeader = groups[0].category.label(translations);
        final secondHeader = groups[1].category.label(translations);
        final scrollView = find.byType(CustomScrollView);
        final pinnedTop =
            tester.getTopLeft(scrollView).dy +
            tester.getSize(find.byType(ShoppingListEntryField)).height;
        double cardTopOf(int groupIndex) =>
            tester.getTopLeft(rowOf(groups[groupIndex].items.first.name)).dy;

        await tester.drag(
          scrollView,
          Offset(0, -(cardTopOf(0) - pinnedTop + 24)),
        );
        await tester.pumpAndSettle();

        expect(cardTopOf(0), lessThan(pinnedTop));
        expect(topOf(tester, firstHeader), moreOrLessEquals(pinnedTop));

        await tester.drag(
          scrollView,
          Offset(0, -(cardTopOf(1) - pinnedTop + 24)),
        );
        await tester.pumpAndSettle();

        expect(topOf(tester, secondHeader), moreOrLessEquals(pinnedTop));
        expect(
          find.text(firstHeader).evaluate().isEmpty ||
              tester.getBottomLeft(find.text(firstHeader)).dy <= pinnedTop,
          isTrue,
        );
      },
    );

    testWidgets('swiping a row to the start removes the item', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addItem(tester, container, 'Butter', MarketCategory.dairy);
      await addItem(tester, container, 'Brot', MarketCategory.bakery);
      final row = rowOf('Butter');

      await tester.drag(row, Offset(-tester.getSize(row).width, 0));
      await tester.pumpAndSettle();

      expect(find.text('Butter'), findsNothing);
      expect(storedItems(container).map((item) => item.name), ['Brot']);
      expect(tester.takeException(), isNull);
    });
  });

  group('item menu', () {
    Future<void> showSampleItem(WidgetTester tester, String itemName) async {
      await tester.scrollUntilVisible(
        find.text(itemName),
        100,
        scrollable: listScrollable,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text(itemName)),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
    }

    Future<void> openSampleItemMenu(
      WidgetTester tester,
      String itemName,
    ) async {
      await showSampleItem(tester, itemName);
      await openItemMenu(tester, itemName);
    }

    testWidgets(
      'tapping the name of an item opens its menu with name, quantity and category and the actions without the recipe',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Milch',
          MarketCategory.dairy,
          quantity: 1.5,
          unit: MeasurementUnit.liter,
        );

        await openItemMenu(tester, 'Milch');

        expect(inSheet(find.text('Milch · 1,5 l')), findsOneWidget);
        expect(inSheet(find.text(categories.dairy)), findsOneWidget);
        expect(inSheet(find.text(itemMenu.edit)), findsOneWidget);
        expect(inSheet(find.text(itemMenu.alternative)), findsOneWidget);
        expect(inSheet(find.text(itemMenu.delete)), findsOneWidget);
        expect(inSheet(find.text(itemMenu.showRecipe)), findsNothing);
        expect(storedItem(container, itemId).checked, isFalse);
      },
    );

    testWidgets('names an item without quantity only by its name', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addItem(tester, container, 'Milch', MarketCategory.dairy);

      await openItemMenu(tester, 'Milch');

      expect(inSheet(find.text('Milch')), findsOneWidget);
    });

    testWidgets(
      'for an item with one recipe shows the recipe action with the recipe title',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: true);

        await openSampleItemMenu(tester, 'Paprika');

        expect(inSheet(find.text(itemMenu.showRecipe)), findsOneWidget);
        expect(inSheet(find.text('Gulasch')), findsOneWidget);
        expect(inSheet(find.text(itemMenu.showRecipes)), findsNothing);
      },
    );

    testWidgets(
      'for an item with several recipes shows their count and toggles their titles on tap',
      (tester) async {
        await openShoppingListTab(tester, withSampleItems: true);

        await openSampleItemMenu(tester, 'Sauerrahm');

        expect(inSheet(find.text(itemMenu.showRecipe)), findsNothing);
        expect(inSheet(find.text(itemMenu.showRecipes)), findsOneWidget);
        expect(inSheet(find.text('2')), findsOneWidget);
        expect(inSheet(find.text('Gulasch')), findsNothing);
        expect(inSheet(find.text('Ofenkartoffeln')), findsNothing);

        await tester.tap(inSheet(find.text(itemMenu.showRecipes)));
        await tester.pumpAndSettle();

        expect(inSheet(find.text('Gulasch')), findsOneWidget);
        expect(inSheet(find.text('Ofenkartoffeln')), findsOneWidget);

        await tester.tap(inSheet(find.text(itemMenu.showRecipes)));
        await tester.pumpAndSettle();

        expect(inSheet(find.text('Gulasch')), findsNothing);
        expect(inSheet(find.text('Ofenkartoffeln')), findsNothing);
      },
    );

    testWidgets(
      'a listed recipe is announced as coming soon and tapping it keeps the menu open and changes nothing',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: true,
        );
        final itemsBefore = storedItems(container);
        await openSampleItemMenu(tester, 'Sauerrahm');
        await tester.tap(inSheet(find.text(itemMenu.showRecipes)));
        await tester.pumpAndSettle();

        expect(
          tester.getSemantics(
            find.bySemanticsLabel(itemMenu.comingSoonLabel(action: 'Gulasch')),
          ),
          isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
        );
        await tester.tap(inSheet(find.text('Gulasch')));
        await tester.pumpAndSettle();

        expect(inSheet(find.text('Ofenkartoffeln')), findsOneWidget);
        expect(find.text(editor.title), findsNothing);
        expect(storedItems(container), itemsBefore);
      },
    );

    testWidgets('edit closes the menu and opens the editor', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addItem(tester, container, 'Milch', MarketCategory.dairy);

      await openItemMenu(tester, 'Milch');
      await tester.tap(inSheet(find.text(itemMenu.edit)));
      await tester.pumpAndSettle();

      expect(find.text(itemMenu.edit), findsNothing);
      expect(find.text(editor.title), findsOneWidget);
    });

    testWidgets('delete closes the menu and removes the item without asking', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addItem(tester, container, 'Butter', MarketCategory.dairy);
      await addItem(tester, container, 'Brot', MarketCategory.bakery);

      await openItemMenu(tester, 'Butter');
      await tester.tap(inSheet(find.text(itemMenu.delete)));
      await tester.pumpAndSettle();

      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Butter'), findsNothing);
      expect(storedItems(container).map((item) => item.name), ['Brot']);
    });

    testWidgets(
      'the placeholders are announced as coming soon and tapping them keeps the menu open and changes nothing',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: true,
        );
        final itemsBefore = storedItems(container);

        await openSampleItemMenu(tester, 'Paprika');
        for (final placeholder in [itemMenu.alternative, itemMenu.showRecipe]) {
          expect(
            tester.getSemantics(
              find.bySemanticsLabel(
                itemMenu.comingSoonLabel(action: placeholder),
              ),
            ),
            isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
          );
          await tester.tap(inSheet(find.text(placeholder)));
          await tester.pumpAndSettle();
        }

        expect(inSheet(find.text(itemMenu.edit)), findsOneWidget);
        expect(find.text(editor.title), findsNothing);
        expect(storedItems(container), itemsBefore);
      },
    );
  });

  group('editor', () {
    testWidgets('long pressing the name of an item opens the editor', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      final itemId = await addItem(
        tester,
        container,
        'Milch',
        MarketCategory.dairy,
      );

      await openEditor(tester, 'Milch');

      expect(find.text(editor.title), findsOneWidget);
      expect(storedItem(container, itemId).checked, isFalse);
    });

    testWidgets(
      'editing name, quantity, unit and category stores them and moves the item to the new category',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Milch',
          MarketCategory.dairy,
        );

        await openEditor(tester, 'Milch');
        await tester.enterText(editorField(editor.name), 'Orangensaft');
        await tester.enterText(editorField(editor.quantity), '1,5');
        await chooseUnit(tester, MeasurementUnit.kilogram);
        await tapVisible(tester, inSheet(find.text(categories.dairy)));
        await chooseMenuEntry(tester, categories.beverages);
        await tapSave(tester);

        expect(find.text(editor.title), findsNothing);
        expect(
          find.descendant(
            of: rowOf('Orangensaft'),
            matching: find.text('1,5 kg'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.ancestor(
              of: find.text(categories.beverages),
              matching: find.byType(ShoppingListGroupSliver),
            ),
            matching: find.text('Orangensaft'),
          ),
          findsOneWidget,
        );
        expect(find.text(categories.dairy), findsNothing);
        final item = storedItem(container, itemId);
        expect(item.name, 'Orangensaft');
        expect(item.quantity, 1.5);
        expect(item.unit, MeasurementUnit.kilogram);
        expect(item.category, MarketCategory.beverages);
      },
    );

    testWidgets(
      'every unit can be chosen through its chip or more and is then the selected chip',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Milch',
          MarketCategory.dairy,
        );

        await openEditor(tester, 'Milch');
        for (final unit in MeasurementUnit.values) {
          await chooseUnit(tester, unit);

          expect(
            tester.getSemantics(unitChip(unit)),
            isSemantics(isButton: true, isSelected: true),
            reason: unit.key,
          );
        }
        await tapSave(tester);

        expect(storedItem(container, itemId).unit, MeasurementUnit.package);
      },
    );

    testWidgets(
      'tapping the selected unit chip and clearing the quantity stores the item without both',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        final itemId = await addItem(
          tester,
          container,
          'Milch',
          MarketCategory.dairy,
          quantity: 2,
          unit: MeasurementUnit.liter,
        );

        await openEditor(tester, 'Milch');
        await tester.enterText(editorField(editor.quantity), '');
        await tapVisible(tester, unitChip(MeasurementUnit.liter));

        expect(unitChip(MeasurementUnit.liter), findsNothing);
        await tapSave(tester);
        final item = storedItem(container, itemId);
        expect(item.quantity, isNull);
        expect(item.unit, isNull);
        expect(
          find.descendant(of: rowOf('Milch'), matching: find.byType(Text)),
          findsOneWidget,
        );
      },
    );

    testWidgets('cancel closes the editor and discards the changes', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      final itemId = await addItem(
        tester,
        container,
        'Milch',
        MarketCategory.dairy,
      );

      await openEditor(tester, 'Milch');
      await tester.enterText(editorField(editor.name), 'Hafermilch');
      await chooseUnit(tester, MeasurementUnit.gram);
      await tapVisible(
        tester,
        find.widgetWithText(OutlinedButton, editor.cancel),
      );

      expect(find.text(editor.title), findsNothing);
      final item = storedItem(container, itemId);
      expect(item.name, 'Milch');
      expect(item.unit, isNull);
    });

    testWidgets('a name of only spaces cannot be saved', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      final itemId = await addItem(
        tester,
        container,
        'Milch',
        MarketCategory.dairy,
      );

      await openEditor(tester, 'Milch');
      await tester.enterText(editorField(editor.name), '   ');
      await tapSave(tester);

      expect(find.text(editor.title), findsOneWidget);
      expect(storedItem(container, itemId).name, 'Milch');
    });

    testWidgets('a quantity of 0 shows an error and cannot be saved', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      final itemId = await addItem(
        tester,
        container,
        'Milch',
        MarketCategory.dairy,
        quantity: 2,
      );

      await openEditor(tester, 'Milch');
      await tester.enterText(editorField(editor.quantity), '0');
      await tester.pump();

      expect(find.text(editor.invalidQuantity), findsOneWidget);
      await tapSave(tester);
      expect(find.text(editor.title), findsOneWidget);
      expect(storedItem(container, itemId).quantity, 2);
    });

    testWidgets('editing an item with recipes keeps its recipe shares', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: true,
      );
      final before = storedItems(container)
          .singleWhere((item) => item.name == 'Sauerrahm');
      await tester.scrollUntilVisible(
        find.text('Sauerrahm'),
        100,
        scrollable: listScrollable,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Sauerrahm')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();

      await openEditor(tester, 'Sauerrahm');
      await tester.enterText(editorField(editor.name), 'Saure Sahne');
      await tapSave(tester);

      final item = storedItem(container, before.id);
      expect(item.name, 'Saure Sahne');
      expect(item.recipeShares, hasLength(2));
      expect(item.recipeShares, before.recipeShares);
    });
  });

  group('list menu', () {
    final menu = shoppingList.menu;

    Future<void> openListMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip(menu.tooltip));
      await tester.pumpAndSettle();
    }

    Finder inMenu(Finder finder) =>
        find.descendant(of: find.byType(BottomSheet), matching: finder);

    Finder inDialog(Finder finder) =>
        find.descendant(of: find.byType(Dialog), matching: finder);

    Finder menuEntry(String title) =>
        inMenu(find.widgetWithText(ShoppingListSheetEntry, title));

    Future<void> tapMenuEntry(WidgetTester tester, String title) async {
      await tester.tap(menuEntry(title));
      await tester.pumpAndSettle();
    }

    Future<void> tapDialogButton(WidgetTester tester, String label) async {
      await tester.tap(inDialog(find.text(label)));
      await tester.pumpAndSettle();
    }

    Future<void> addOneOpenAndTwoCheckedItems(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await addItem(tester, container, 'Milch', MarketCategory.dairy);
      await check(
        tester,
        container,
        await addItem(tester, container, 'Brot', MarketCategory.bakery),
      );
      await check(
        tester,
        container,
        await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
      );
    }

    final customOrder = [
      MarketCategory.beverages,
      ...MarketCategory.values.where(
        (category) => category != MarketCategory.beverages,
      ),
    ];

    Future<void> addTwoItemsWithCustomOrder(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await addItem(tester, container, 'Milch', MarketCategory.dairy);
      await addItem(tester, container, 'Kaffee', MarketCategory.beverages);
      await write(
        tester,
        container,
        (repository, list) => repository.setCategoryOrder(customOrder),
      );
    }

    testWidgets(
      'removing the checked items after confirming keeps only the open items',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addOneOpenAndTwoCheckedItems(tester, container);

        await openListMenu(tester);
        await tapMenuEntry(tester, menu.deleteChecked);

        expect(
          inDialog(
            find.text(
              menu.deleteCheckedDialog.namedMessage(
                n: 2,
                names: 'Brot und Kaffee',
              ),
            ),
          ),
          findsOneWidget,
        );
        await tapDialogButton(tester, menu.deleteCheckedDialog.confirm(n: 2));

        expect(storedItems(container).map((item) => item.name), ['Milch']);
        expect(find.byType(ShoppingListCheckedSectionSliver), findsNothing);
      },
    );

    testWidgets(
      'the removal of more than three checked items names only their count',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        for (final name in ['Brot', 'Kaffee', 'Tee', 'Reis']) {
          await check(
            tester,
            container,
            await addItem(tester, container, name, MarketCategory.bakery),
          );
        }

        await openListMenu(tester);
        await tapMenuEntry(tester, menu.deleteChecked);

        expect(
          inDialog(find.text(menu.deleteCheckedDialog.countMessage(n: 4))),
          findsOneWidget,
        );
        expect(
          inDialog(find.text(menu.deleteCheckedDialog.confirm(n: 4))),
          findsOneWidget,
        );
      },
    );

    testWidgets('cancelling the removal of the checked items keeps all items', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addOneOpenAndTwoCheckedItems(tester, container);

      await openListMenu(tester);
      await tapMenuEntry(tester, menu.deleteChecked);
      await tapDialogButton(tester, menu.deleteCheckedDialog.cancel);

      expect(storedItems(container), hasLength(3));
    });

    testWidgets(
      'clearing the list after confirming removes all items and keeps the category order',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addTwoItemsWithCustomOrder(tester, container);

        await openListMenu(tester);
        await tapMenuEntry(tester, menu.deleteAll);
        await tapDialogButton(tester, menu.deleteAllDialog.confirm(n: 2));

        expect(storedItems(container), isEmpty);
        expect(find.byType(ShoppingListEmptyState), findsOneWidget);
        expect(
          container.read(marketCategoryOrderProvider).requireValue,
          customOrder,
        );
      },
    );

    testWidgets('clearing the list names up to three items in the list order', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addOneOpenAndTwoCheckedItems(tester, container);

      await openListMenu(tester);
      await tapMenuEntry(tester, menu.deleteAll);

      expect(
        inDialog(
          find.text(
            menu.deleteAllDialog.namedMessage(
              n: 3,
              names: 'Milch, Brot und Kaffee',
            ),
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('cancelling clearing the list keeps all items', (tester) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addTwoItemsWithCustomOrder(tester, container);

      await openListMenu(tester);
      await tapMenuEntry(tester, menu.deleteAll);
      await tapDialogButton(tester, menu.deleteAllDialog.cancel);

      expect(storedItems(container), hasLength(2));
    });

    testWidgets('shows the entries in sections with the affected item counts', (
      tester,
    ) async {
      final container = await openShoppingListTab(
        tester,
        withSampleItems: false,
      );
      await addOneOpenAndTwoCheckedItems(tester, container);

      await openListMenu(tester);

      final entryTops = [
        menu.deleteChecked,
        menu.deleteAll,
        menu.sortCategories,
        translations.settings.title,
      ].map((entry) => tester.getTopLeft(menuEntry(entry)).dy).toList();
      expect(entryTops, orderedEquals([...entryTops]..sort()));
      expect(
        find.descendant(
          of: menuEntry(menu.deleteChecked),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: menuEntry(menu.deleteAll),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'without checked items removing the checked items does nothing but clearing the list opens its confirmation',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addItem(tester, container, 'Milch', MarketCategory.dairy);

        await openListMenu(tester);
        await tapMenuEntry(tester, menu.deleteChecked);

        expect(find.byType(Dialog), findsNothing);
        expect(
          find.descendant(
            of: menuEntry(menu.deleteChecked),
            matching: find.text('0'),
          ),
          findsNothing,
        );

        await tapMenuEntry(tester, menu.deleteAll);

        expect(find.byType(Dialog), findsOneWidget);
      },
    );

    testWidgets('with an empty list clearing the list does nothing', (
      tester,
    ) async {
      await openShoppingListTab(tester, withSampleItems: false);

      await openListMenu(tester);
      await tapMenuEntry(tester, menu.deleteAll);

      expect(find.byType(Dialog), findsNothing);
      expect(menuEntry(menu.deleteAll), findsOneWidget);
    });

    Future<void> clearCheckedSectionAndConfirm(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(ShoppingListCheckedSectionSliver),
          matching: find.widgetWithText(
            TextButton,
            shoppingList.checkedSectionClear,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapDialogButton(tester, menu.deleteCheckedDialog.confirm(n: 1));
    }

    Future<void> addOneOpenAndOneCheckedItem(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      await addItem(tester, container, 'Milch', MarketCategory.dairy);
      await check(
        tester,
        container,
        await addItem(tester, container, 'Kaffee', MarketCategory.beverages),
      );
    }

    testWidgets(
      'clearing the checked section after confirming keeps only the open items',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
        );
        await addOneOpenAndOneCheckedItem(tester, container);

        await clearCheckedSectionAndConfirm(tester);

        expect(storedItems(container).map((item) => item.name), ['Milch']);
      },
    );

    testWidgets(
      'clearing the collapsed checked section after confirming removes the checked items',
      (tester) async {
        final container = await openShoppingListTab(
          tester,
          withSampleItems: false,
          storedPreferences: {
            PreferenceKeys.shoppingListCheckedExpanded: false,
          },
        );
        await addOneOpenAndOneCheckedItem(tester, container);

        await clearCheckedSectionAndConfirm(tester);

        expect(storedItems(container).map((item) => item.name), ['Milch']);
      },
    );
  });

  group('before the first sync', () {
    final loading = shoppingList.loading;

    testWidgets(
      'shows the loading state without the entry field and, while online, without the offline hint',
      (tester) async {
        await openShoppingListTabWith(
          tester,
          shoppingList: null,
          firstSyncCompleted: false,
        );

        expect(find.text(loading.title), findsOneWidget);
        expect(find.text(loading.offline), findsNothing);
        expect(find.text(title), findsOneWidget);
        expect(find.byType(ShoppingListEntryField), findsNothing);
        expect(find.byType(TextField), findsNothing);
      },
    );

    testWidgets(
      'without a network adds the offline hint to the loading state',
      (tester) async {
        final container = await openShoppingListTabWith(
          tester,
          shoppingList: null,
          firstSyncCompleted: false,
        );

        container.read(networkAvailableProvider.notifier).state = false;
        await tester.pumpAndSettle();

        expect(find.text(loading.title), findsOneWidget);
        expect(find.text(loading.offline), findsOneWidget);
      },
    );

    testWidgets('shows the list once the first sync brings it', (tester) async {
      final container = await openShoppingListTabWith(
        tester,
        shoppingList: null,
        firstSyncCompleted: false,
      );

      await completeFirstSync(
        tester,
        container,
        account,
        shoppingList: const TestShoppingList(
          items: [TestShoppingListItem('Milch', MarketCategory.dairy)],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(loading.title), findsNothing);
      expect(find.byType(ShoppingListEntryField), findsOneWidget);
      expect(inOpenGroups('Milch'), findsOneWidget);
    });

    testWidgets(
      'after the first sync without a list creates no list and shows the hint to create one instead of the loading state',
      (tester) async {
        final container = await openShoppingListTabWith(
          tester,
          shoppingList: null,
        );
        container.read(networkAvailableProvider.notifier).state = false;
        await tester.pumpAndSettle();

        final database = container.read(appDatabaseProvider);
        expect(
          await tester.runAsync(
            () => database.select(database.shoppingLists).get(),
          ),
          isEmpty,
        );
        expect(find.text(shoppingList.lists.noList.title), findsOneWidget);
        expect(find.text(shoppingList.lists.noList.create), findsOneWidget);
        expect(find.text(loading.title), findsNothing);
        expect(find.text(loading.offline), findsNothing);
        expect(find.byType(ShoppingListEntryField), findsNothing);
      },
    );
  });

  group('list name', () {
    Finder inHeader(String text) =>
        find.descendant(of: find.byType(HomeHeader), matching: find.text(text));

    Future<void> openListMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'a list without a name shows the default name in the header and the list menu',
      (tester) async {
        await openShoppingListTabWith(
          tester,
          shoppingList: const TestShoppingList(),
        );

        expect(inHeader(shoppingList.defaultName), findsOneWidget);
        await openListMenu(tester);
        expect(inSheet(find.text(shoppingList.defaultName)), findsOneWidget);
      },
    );

    testWidgets('a named list shows its name in the header and the list menu', (
      tester,
    ) async {
      await openShoppingListTabWith(
        tester,
        shoppingList: const TestShoppingList(name: 'Wocheneinkauf'),
      );

      expect(inHeader('Wocheneinkauf'), findsOneWidget);
      expect(inHeader(shoppingList.defaultName), findsNothing);
      await openListMenu(tester);
      expect(inSheet(find.text('Wocheneinkauf')), findsOneWidget);
    });
  });

  group('limits', () {
    final limits = shoppingList.limits;

    Future<int> queuedCommandCount(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      final database = container.read(appDatabaseProvider);
      final commands = await tester.runAsync(
        () => database.select(database.syncCommands).get(),
      );
      return commands!.length;
    }

    Future<ProviderContainer> openListWithMilk(WidgetTester tester) =>
        openShoppingListTabWith(
          tester,
          shoppingList: const TestShoppingList(
            items: [TestShoppingListItem('Milch', MarketCategory.dairy)],
          ),
        );

    testWidgets(
      'saving a name longer than the server accepts explains the limit and keeps the item',
      (tester) async {
        final container = await openListWithMilk(tester);
        await openEditor(tester, 'Milch');

        // The field counts each emoji as one character, the server as two
        // UTF-16 units.
        await tester.enterText(editorField(editor.name), '\u{1F600}' * 200);
        await tapSave(tester);

        expect(find.text(limits.itemName), findsOneWidget);
        expect(storedItems(container).single.name, 'Milch');
        expect(await queuedCommandCount(tester, container), 0);
      },
    );

    testWidgets(
      'saving a quantity beyond the limit explains it and keeps the item',
      (tester) async {
        final container = await openListWithMilk(tester);
        await openEditor(tester, 'Milch');

        await tester.enterText(editorField(editor.quantity), '1000000');
        await tapSave(tester);

        expect(find.text(limits.quantity), findsOneWidget);
        expect(storedItems(container).single.quantity, isNull);
        expect(await queuedCommandCount(tester, container), 0);
      },
    );

    testWidgets('adding to a full list explains the limit and adds nothing', (
      tester,
    ) async {
      final container = await openShoppingListTabWith(
        tester,
        shoppingList: TestShoppingList(
          items: [
            for (var index = 0; index < 1000; index++)
              TestShoppingListItem(
                'Artikel $index',
                MarketCategory.miscellaneous,
              ),
          ],
        ),
      );

      await enterAndSubmit(tester, '2 Liter Milch');
      await finishParsing(tester);

      expect(find.text(limits.itemsPerList), findsOneWidget);
      expect(storedItems(container), hasLength(1000));
      expect(await queuedCommandCount(tester, container), 0);
    });
  });

  group('lists', () {
    final lists = shoppingList.lists;
    final menu = shoppingList.menu;
    final deleteDialog = menu.deleteListDialog;

    const drugstore = TestShoppingList(
      id: 'drugstore',
      name: 'Drogerie',
      items: [
        TestShoppingListItem('Seife', MarketCategory.personalCare),
        TestShoppingListItem('Zahnpasta', MarketCategory.personalCare),
      ],
    );
    const weekend = TestShoppingList(id: 'weekend', name: 'Wochenende');
    const defaultList = TestShoppingList(
      items: [
        TestShoppingListItem('Milch', MarketCategory.dairy),
        TestShoppingListItem('Brot', MarketCategory.bakery, checked: true),
      ],
    );

    Finder inHeader(Finder finder) =>
        find.descendant(of: find.byType(HomeHeader), matching: finder);

    Finder inDialog(Finder finder) =>
        find.descendant(of: find.byType(Dialog), matching: finder);

    Finder sheetEntry(String label) =>
        inSheet(find.widgetWithText(ShoppingListSheetEntry, label));

    Future<void> storeLists(
      WidgetTester tester,
      ProviderContainer container,
      List<TestShoppingList> lists,
    ) async {
      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => database.transaction(() async {
          for (final list in lists) {
            await storeShoppingList(database, list);
          }
        }),
      );
      await tester.pumpAndSettle();
    }

    Future<ProviderContainer> openTabWithLists(
      WidgetTester tester, {
      List<TestShoppingList> otherLists = const [drugstore],
    }) async {
      final container = await openShoppingListTabWith(
        tester,
        shoppingList: defaultList,
      );
      await storeLists(tester, container, otherLists);
      return container;
    }

    Future<void> openSwitcher(WidgetTester tester, String title) async {
      await tester.tap(inHeader(find.text(title)));
      await tester.pumpAndSettle();
    }

    Future<void> openList(WidgetTester tester, String name) async {
      await openSwitcher(tester, shoppingList.defaultName);
      await tester.tap(sheetEntry(name));
      await tester.pumpAndSettle();
    }

    Future<void> tapMenuEntry(WidgetTester tester, String label) async {
      await tester.tap(find.byTooltip(menu.tooltip));
      await tester.pumpAndSettle();
      await tester.ensureVisible(sheetEntry(label));
      await tester.pumpAndSettle();
      await tester.tap(sheetEntry(label));
      await tester.pumpAndSettle();
    }

    Future<void> tapDialogButton(WidgetTester tester, String label) async {
      // Rebuilds the dialog so the button's callback sees the entered text.
      await tester.pump();
      await tester.tap(inDialog(find.text(label)));
      await tester.pumpAndSettle();
    }

    Future<List<List<Object?>>> queuedListCommands(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      final database = container.read(appDatabaseProvider);
      final commands = await tester.runAsync(
        () => database.select(database.syncCommands).get(),
      );
      return [
        for (final command in commands!)
          if (command.dataType == 'shoppingList')
            [
              command.kind,
              command.scopeId == command.recordId,
              switch (command.fields) {
                final fields? => jsonDecode(fields),
                null => null,
              },
            ],
      ];
    }

    testWidgets('the header shows the open item count under the title', (
      tester,
    ) async {
      await openShoppingListTabWith(tester, shoppingList: defaultList);

      expect(
        inHeader(find.text(shoppingList.openItemCount(n: 1))),
        findsOneWidget,
      );
    });

    testWidgets(
      'tapping the title shows every list with its open item count and marks the opened one',
      (tester) async {
        await openTabWithLists(tester);

        await openSwitcher(tester, shoppingList.defaultName);

        expect(inSheet(find.text(lists.title)), findsOneWidget);
        expect(
          find.descendant(
            of: sheetEntry(shoppingList.defaultName),
            matching: find.text(shoppingList.openItemCount(n: 1)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheetEntry('Drogerie'),
            matching: find.text(shoppingList.openItemCount(n: 2)),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheetEntry(shoppingList.defaultName),
            matching: find.byIcon(Icons.check),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheetEntry('Drogerie'),
            matching: find.byIcon(Icons.check),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'tapping a list in the sheet opens it and stores it as the last opened list',
      (tester) async {
        final container = await openTabWithLists(tester);

        await openList(tester, 'Drogerie');

        expect(find.byType(BottomSheet), findsNothing);
        expect(inHeader(find.text('Drogerie')), findsOneWidget);
        expect(inOpenGroups('Seife'), findsOneWidget);
        expect(inOpenGroups('Milch'), findsNothing);
        expect(
          container
              .read(sharedPreferencesProvider)
              .getString(PreferenceKeys.lastOpenedShoppingListId),
          drugstore.id,
        );
      },
    );

    testWidgets('the corner button expands the sheet to the full height', (
      tester,
    ) async {
      await openTabWithLists(tester);
      await openSwitcher(tester, shoppingList.defaultName);
      final collapsedHeight = tester.getSize(find.byType(BottomSheet)).height;

      await tester.tap(find.byTooltip(lists.expand));
      await tester.pumpAndSettle();

      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final topPadding = tester.view.padding.top / tester.view.devicePixelRatio;
      expect(
        tester.getSize(find.byType(BottomSheet)).height,
        allOf(greaterThan(collapsedHeight), screenHeight - topPadding),
      );
      expect(find.byTooltip(lists.collapse), findsOneWidget);
    });

    testWidgets('new items from the entry field land in the opened list', (
      tester,
    ) async {
      final container = await openTabWithLists(tester);
      await openList(tester, 'Drogerie');

      await enterAndSubmit(tester, 'Duschgel');
      await finishParsing(tester);

      final item = storedItems(container)
          .singleWhere((item) => item.name == 'Duschgel');
      expect(item.listId, drugstore.id);
      expect(inOpenGroups('Duschgel'), findsOneWidget);
    });

    group('new list', () {
      Future<void> startNewList(WidgetTester tester) async {
        await openSwitcher(tester, shoppingList.defaultName);
        await tester.tap(inSheet(find.text(lists.newList)));
        await tester.pumpAndSettle();
      }

      testWidgets(
        'creates the list with the entered name, opens it and queues its create',
        (tester) async {
          final container = await openShoppingListTabWith(
            tester,
            shoppingList: defaultList,
          );

          await startNewList(tester);
          await tester.enterText(
            inDialog(find.byType(TextField)),
            '  Grillabend ',
          );
          await tapDialogButton(tester, lists.createDialog.confirm);

          expect(find.byType(Dialog), findsNothing);
          expect(inHeader(find.text('Grillabend')), findsOneWidget);
          expect(find.byType(ShoppingListEmptyState), findsOneWidget);
          expect(await queuedListCommands(tester, container), [
            [
              'create',
              true,
              {'name': 'Grillabend'},
            ],
          ]);
        },
      );

      testWidgets('cannot be created with an empty name or only spaces', (
        tester,
      ) async {
        final container = await openShoppingListTabWith(
          tester,
          shoppingList: defaultList,
        );
        await startNewList(tester);
        Finder confirmButton() => inDialog(
          find.widgetWithText(FilledButton, lists.createDialog.confirm),
        );

        expect(tester.widget<FilledButton>(confirmButton()).onPressed, isNull);
        await tester.enterText(inDialog(find.byType(TextField)), '   ');
        await tester.pump();
        expect(tester.widget<FilledButton>(confirmButton()).onPressed, isNull);

        await tapDialogButton(tester, lists.createDialog.cancel);
        expect(await queuedListCommands(tester, container), isEmpty);
        expect(inHeader(find.text(shoppingList.defaultName)), findsOneWidget);
      });

      testWidgets('takes at most 100 characters for the name', (tester) async {
        final container = await openShoppingListTabWith(
          tester,
          shoppingList: defaultList,
        );

        await startNewList(tester);
        await tester.enterText(inDialog(find.byType(TextField)), 'a' * 101);
        await tapDialogButton(tester, lists.createDialog.confirm);

        expect(await queuedListCommands(tester, container), [
          [
            'create',
            true,
            {'name': 'a' * 100},
          ],
        ]);
      });

      testWidgets('at 42 own lists the button does nothing', (tester) async {
        final container = await openTabWithLists(
          tester,
          otherLists: [
            for (var number = 1; number < 42; number++)
              TestShoppingList(id: 'list-$number', name: 'Liste $number'),
          ],
        );

        await startNewList(tester);

        expect(find.byType(Dialog), findsNothing);
        expect(
          tester
              .widget<ButtonStyleButton>(
                find.ancestor(
                  of: find.text(lists.newList),
                  matching: find.bySubtype<ButtonStyleButton>(),
                ),
              )
              .onPressed,
          isNull,
        );
        expect(await queuedListCommands(tester, container), isEmpty);
      });
    });

    testWidgets('renaming changes the name of the opened list', (tester) async {
      final container = await openTabWithLists(tester);
      await openList(tester, 'Drogerie');

      await tapMenuEntry(tester, menu.rename);
      expect(
        tester
            .widget<TextField>(inDialog(find.byType(TextField)))
            .controller!
            .text,
        'Drogerie',
      );
      await tester.enterText(inDialog(find.byType(TextField)), 'Apotheke');
      await tapDialogButton(tester, lists.renameDialog.confirm);

      expect(inHeader(find.text('Apotheke')), findsOneWidget);
      expect(await queuedListCommands(tester, container), [
        [
          'setFields',
          true,
          {'name': 'Apotheke'},
        ],
      ]);
    });

    testWidgets(
      'the pen in the sheet renames that list and keeps the opened list and the sheet',
      (tester) async {
        final container = await openTabWithLists(tester);
        await openSwitcher(tester, shoppingList.defaultName);

        await tester.tap(
          inSheet(find.byTooltip(lists.renameList(name: 'Drogerie'))),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(inDialog(find.byType(TextField)))
              .controller!
              .text,
          'Drogerie',
        );
        await tester.enterText(inDialog(find.byType(TextField)), 'Apotheke');
        await tapDialogButton(tester, lists.renameDialog.confirm);

        expect(sheetEntry('Apotheke'), findsOneWidget);
        expect(sheetEntry('Drogerie'), findsNothing);
        expect(inHeader(find.text(shoppingList.defaultName)), findsOneWidget);
        expect(await queuedListCommands(tester, container), [
          [
            'setFields',
            true,
            {'name': 'Apotheke'},
          ],
        ]);
      },
    );

    group('deleting', () {
      testWidgets(
        'asks with the name and the item count and cancelling keeps the list',
        (tester) async {
          final container = await openTabWithLists(tester);
          await openList(tester, 'Drogerie');

          await tapMenuEntry(tester, menu.deleteList);

          expect(
            inDialog(find.text(deleteDialog.title(name: 'Drogerie'))),
            findsOneWidget,
          );
          expect(
            inDialog(find.text(deleteDialog.message(n: 2))),
            findsOneWidget,
          );
          await tapDialogButton(tester, deleteDialog.cancel);
          expect(inHeader(find.text('Drogerie')), findsOneWidget);
          expect(await queuedListCommands(tester, container), isEmpty);
        },
      );

      testWidgets(
        'after confirming removes the list with its items, queues its delete and opens the next list by name without the hint',
        (tester) async {
          final container = await openTabWithLists(
            tester,
            otherLists: const [drugstore, weekend],
          );
          await openList(tester, 'Drogerie');

          await tapMenuEntry(tester, menu.deleteList);
          await tapDialogButton(tester, deleteDialog.confirm);

          expect(inHeader(find.text('Wochenende')), findsOneWidget);
          expect(find.text(lists.unavailable), findsNothing);
          expect(find.byType(BottomSheet), findsNothing);
          expect(
            container
                .read(shoppingListsProvider)
                .requireValue
                .map((list) => list.name),
            ['', 'Wochenende'],
          );
          final database = container.read(appDatabaseProvider);
          final remainingItems = await tester.runAsync(
            () => database.select(database.shoppingListItems).get(),
          );
          expect(
            remainingItems!.where((item) => item.scopeId == drugstore.id),
            isEmpty,
          );
          expect(await queuedListCommands(tester, container), [
            ['delete', true, null],
          ]);
        },
      );

      testWidgets(
        'the last list shows the hint with the button that creates a list',
        (tester) async {
          final container = await openShoppingListTabWith(
            tester,
            shoppingList: defaultList,
          );

          await tapMenuEntry(tester, menu.deleteList);
          await tapDialogButton(tester, deleteDialog.confirm);

          expect(find.text(lists.noList.title), findsOneWidget);
          expect(find.text(lists.unavailable), findsNothing);
          expect(find.byType(ShoppingListEntryField), findsNothing);

          await tester.tap(find.text(lists.noList.create));
          await tester.pumpAndSettle();
          await tester.enterText(inDialog(find.byType(TextField)), 'Neustart');
          await tapDialogButton(tester, lists.createDialog.confirm);

          expect(inHeader(find.text('Neustart')), findsOneWidget);
          expect(find.byType(ShoppingListEntryField), findsOneWidget);
          expect(
            (await queuedListCommands(
              tester,
              container,
            )).map((command) => command.first),
            ['delete', 'create'],
          );
        },
      );
    });

    testWidgets(
      'when the opened list disappears elsewhere opens the sheet with the hint and the next list',
      (tester) async {
        final container = await openTabWithLists(tester);
        await openList(tester, 'Drogerie');

        final database = container.read(appDatabaseProvider);
        await tester.runAsync(
          () => (database.delete(
            database.shoppingLists,
          )..where((list) => list.id.equals(drugstore.id))).go(),
        );
        await tester.pumpAndSettle();

        expect(inSheet(find.text(lists.unavailable)), findsOneWidget);
        expect(inSheet(find.text('Drogerie')), findsNothing);
        expect(inHeader(find.text(shoppingList.defaultName)), findsOneWidget);
      },
    );
  });
}
