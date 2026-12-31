import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/categories/shopping_category_group.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_category_group_section.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';
import '../../../../../helpers/reduced_motion.dart';

const _shortDuration = Duration(milliseconds: 200);

ShoppingItem _item(String name, {bool checked = false}) => ShoppingItem(
  id: name,
  listId: 'list',
  name: name,
  quantity: null,
  unitKey: null,
  category: MarketCategory.vegetables,
  checked: checked,
  aiPending: false,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: null,
);

ShoppingCategoryGroup _group(List<ShoppingItem> items) =>
    ShoppingCategoryGroup(category: MarketCategory.vegetables, items: items);

class _Calls {
  final toggled = <ShoppingItem>[];
  final menuOpened = <ShoppingItem>[];
  int sectionToggles = 0;
}

Future<_Calls> _pumpSection(
  WidgetTester tester,
  ValueNotifier<ShoppingCategoryGroup> group, {
  ShoppingItem Function(ShoppingItem removedItem)? latestItemOf,
  bool isExpanded = true,
}) async {
  final calls = _Calls();
  await pumpView(
    tester,
    ValueListenableBuilder(
      valueListenable: group,
      builder: (context, value, child) => CustomScrollView(
        slivers: [
          ShoppingCategoryGroupSection(
            group: value,
            isExpanded: isExpanded,
            onToggleSection: () => calls.sectionToggles++,
            actions: (
              onToggleChecked: calls.toggled.add,
              onOpenMenu: calls.menuOpened.add,
              onEdit: (_) {},
              onDelete: (_) async => false,
            ),
            latestItemOf: latestItemOf,
          ),
        ],
      ),
    ),
  );
  return calls;
}

double _sectionExtent(WidgetTester tester) => tester
    .renderObject<RenderSliver>(
      find.byType(SliverMainAxisGroup, skipOffstage: false),
    )
    .geometry!
    .scrollExtent;

void main() {
  group('ShoppingCategoryGroupSection', () {
    testWidgets('shows the category name with the count right after it as a '
        'header, a row per item and a divider above every row but the first', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpSection(
        tester,
        ValueNotifier(_group([_item('Eins'), _item('Zwei'), _item('Drei')])),
      );

      expect(find.text('Gemüse · 3'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Gemüse · 3')),
        isSemantics(isButton: true, isHeader: true, isExpanded: true),
      );
      expect(find.byType(ShoppingItemRow), findsNWidgets(3));
      expect(find.byType(Divider), findsNWidgets(2));
      handle.dispose();
    });

    testWidgets('a tap anywhere on the header reports the toggle', (
      tester,
    ) async {
      final calls = await _pumpSection(
        tester,
        ValueNotifier(_group([_item('Eins')])),
      );

      await tester.tap(find.text('Gemüse · 1'));
      await tester.tap(find.byType(CategoryTile));

      expect(calls.sectionToggles, 2);
    });

    testWidgets('collapsed shows only the header with the count of open items '
        'as a collapsed button and no rows', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpSection(
        tester,
        ValueNotifier(_group([_item('Eins'), _item('Zwei')])),
        isExpanded: false,
      );

      expect(find.text('Gemüse · 2'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Gemüse · 2')),
        isSemantics(isButton: true, isHeader: true, isExpanded: false),
      );
      expect(find.byType(ShoppingItemRow), findsNothing);
      expect(find.text('Eins'), findsNothing);
      handle.dispose();
    });

    testWidgets('a single item has no divider', (tester) async {
      await _pumpSection(tester, ValueNotifier(_group([_item('Eins')])));

      expect(find.byType(ShoppingItemRow), findsOneWidget);
      expect(find.byType(Divider), findsNothing);
    });

    testWidgets('centres the header tile over the check circle of a row', (
      tester,
    ) async {
      await _pumpSection(tester, ValueNotifier(_group([_item('Eins')])));

      expect(
        tester.getCenter(find.byType(CheckCircle)).dx,
        closeTo(tester.getCenter(find.byType(CategoryTile)).dx, 1),
      );
    });

    testWidgets('ends the header with the chevron 12 px before the edge of '
        'the card', (tester) async {
      await _pumpSection(tester, ValueNotifier(_group([_item('Eins')])));

      expect(
        tester.getRect(find.byIcon(Symbols.expand_more_rounded)).right,
        tester.getRect(find.byType(CustomScrollView)).right -
            AppSpacing.screenMargin -
            12,
      );
    });

    testWidgets(
      'a row spans the card from edge to edge, its check target spans '
      '48 px from the start edge and the name starts 12 px after the circle',
      (tester) async {
        final calls = await _pumpSection(
          tester,
          ValueNotifier(_group([_item('Eins')])),
        );
        final row = tester.getRect(find.byType(ShoppingItemRow));
        final scrollView = tester.getRect(find.byType(CustomScrollView));

        expect(
          (row.left, row.right),
          (
            scrollView.left + AppSpacing.screenMargin,
            scrollView.right - AppSpacing.screenMargin,
          ),
        );
        await tester.tapAt(Offset(row.left + 2, row.center.dy));
        await tester.tapAt(Offset(row.left + 46, row.center.dy));

        expect((calls.toggled.length, calls.menuOpened.length), (2, 0));
        expect(
          tester.getRect(find.text('Eins')).left,
          greaterThanOrEqualTo(
            tester.getRect(find.byType(CheckCircle)).right + 12,
          ),
        );
      },
    );

    testWidgets(
      'a tap on the check circle toggles and a tap on the name opens the '
      'menu of that item',
      (tester) async {
        final second = _item('Zwei');
        final calls = await _pumpSection(
          tester,
          ValueNotifier(_group([_item('Eins'), second])),
        );

        await tester.tap(find.byType(CheckCircle).at(1));
        await tester.tap(find.text('Zwei'));

        expect(calls.toggled, [second]);
        expect(calls.menuOpened, [second]);
      },
    );

    testWidgets('keeps the last count while the section hides and has no '
        'extent after the short duration', (tester) async {
      final group = ValueNotifier(_group([_item('Eins')]));
      await _pumpSection(tester, group);
      expect(_sectionExtent(tester), greaterThan(0));

      group.value = _group([]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Gemüse · 1', skipOffstage: false), findsOneWidget);
      expect(_sectionExtent(tester), greaterThan(0));

      await tester.pumpAndSettle(_shortDuration);

      expect(_sectionExtent(tester), 0);
    });

    testWidgets('hides in the same frame under reduced motion', (tester) async {
      disableAnimations(tester);
      final group = ValueNotifier(_group([_item('Eins')]));
      await _pumpSection(tester, group);

      group.value = _group([]);
      await tester.pump();

      expect(_sectionExtent(tester), 0);
    });

    testWidgets('shows the latest version of an item while its row leaves', (
      tester,
    ) async {
      final leaving = _item('Eins');
      final group = ValueNotifier(_group([leaving, _item('Zwei')]));
      await _pumpSection(
        tester,
        group,
        latestItemOf: (removedItem) => removedItem.copyWith(checked: true),
      );
      bool isCheckedCircle(Widget widget) =>
          widget is CheckCircle && widget.isChecked;
      expect(find.byWidgetPredicate(isCheckedCircle), findsNothing);

      group.value = _group([_item('Zwei')]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byWidgetPredicate(isCheckedCircle), findsOneWidget);
      expect(find.text('Eins'), findsOneWidget);
    });
  });
}
