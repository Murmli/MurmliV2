import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/sections/shopping_checked_section.dart';
import 'package:app/app/ui_kit/components/motion/reveal_transition.dart';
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

ShoppingItem _item(String name) => ShoppingItem(
  id: name,
  listId: 'list',
  name: name,
  quantity: null,
  unitKey: null,
  category: MarketCategory.vegetables,
  checked: true,
  aiPending: false,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: null,
);

class _Calls {
  int toggledSection = 0;
  int toggledItem = 0;
  int menuOpened = 0;
}

class _State {
  const _State(this.items, {this.isExpanded = true});

  final List<ShoppingItem> items;
  final bool isExpanded;
}

Future<_Calls> _pumpSection(
  WidgetTester tester,
  ValueNotifier<_State> state,
) async {
  final calls = _Calls();
  await pumpView(
    tester,
    ValueListenableBuilder(
      valueListenable: state,
      builder: (context, value, child) => CustomScrollView(
        slivers: [
          ShoppingCheckedSection(
            items: value.items,
            isExpanded: value.isExpanded,
            onToggleCheckedSection: () => calls.toggledSection++,
            actions: (
              onToggleChecked: (_) => calls.toggledItem++,
              onOpenMenu: (_) => calls.menuOpened++,
              onEdit: (_) {},
              onDelete: (_) async => false,
            ),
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

Finder _rows() => find.byType(ShoppingItemRow, skipOffstage: false);

double _revealedRowHeight(WidgetTester tester) => tester
    .getSize(
      find.ancestor(
        of: _rows(),
        matching: find.byType(RevealTransition, skipOffstage: false),
      ),
    )
    .height;

void main() {
  group('ShoppingCheckedSection', () {
    testWidgets('shows the count in the header and a checked row per item', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpSection(
        tester,
        ValueNotifier(_State([_item('A'), _item('B')])),
      );

      expect(find.text('Abgehakt · 2'), findsOneWidget);
      expect(_rows(), findsNWidgets(2));
      expect(find.byType(Divider), findsOneWidget);
      expect(find.bySemanticsLabel('A wieder öffnen'), findsOneWidget);
      expect(find.bySemanticsLabel('B wieder öffnen'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('reports a header button that is expanded or collapsed', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final state = ValueNotifier(_State([_item('A')]));
      await _pumpSection(tester, state);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Abgehakt · 1')),
        isSemantics(isButton: true, isHeader: true, isExpanded: true),
      );

      state.value = _State([_item('A')], isExpanded: false);
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.bySemanticsLabel('Abgehakt · 1')),
        isSemantics(isButton: true, isHeader: true, isExpanded: false),
      );
      handle.dispose();
    });

    testWidgets('leads the header with a check tile in the size of a category '
        'header tile and ends it with the chevron', (tester) async {
      await _pumpSection(tester, ValueNotifier(_State([_item('A')])));

      final tile = tester.getRect(
        find.ancestor(
          of: find.byIcon(Symbols.check_rounded).first,
          matching: find.byType(CategoryTile),
        ),
      );
      final label = tester.getRect(find.text('Abgehakt · 1'));
      final chevron = tester.getRect(find.byIcon(Symbols.expand_more_rounded));

      expect(tile.size, Size.square(CategoryTileSize.sectionHeader.edge));
      expect(tile.right, lessThan(label.left));
      expect(label.right, lessThanOrEqualTo(chevron.left));
    });

    testWidgets('centres the header tile over the check circle of a row', (
      tester,
    ) async {
      await _pumpSection(tester, ValueNotifier(_State([_item('A')])));

      final tile = tester.getRect(
        find.ancestor(
          of: find.byIcon(Symbols.check_rounded).first,
          matching: find.byType(CategoryTile),
        ),
      );

      expect(
        tester.getCenter(find.byType(CheckCircle)).dx,
        closeTo(tile.center.dx, 1),
      );
    });

    testWidgets('ends the header with the chevron 12 px before the edge of '
        'the card', (tester) async {
      await _pumpSection(tester, ValueNotifier(_State([_item('A')])));

      expect(
        tester.getRect(find.byIcon(Symbols.expand_more_rounded)).right,
        tester.getRect(find.byType(CustomScrollView)).right -
            AppSpacing.screenMargin -
            12,
      );
    });

    testWidgets('a tap on the header only toggles the section', (tester) async {
      final calls = await _pumpSection(
        tester,
        ValueNotifier(_State([_item('A')])),
      );

      await tester.tap(find.text('Abgehakt · 1'));

      expect((calls.toggledSection, calls.toggledItem), (1, 0));
    });

    testWidgets('collapsed shows no row and expanding builds them', (
      tester,
    ) async {
      disableAnimations(tester);
      final state = ValueNotifier(_State([_item('A')], isExpanded: false));
      await _pumpSection(tester, state);

      expect(_rows(), findsNothing);
      expect(find.text('Abgehakt · 1'), findsOneWidget);

      state.value = _State([_item('A')]);
      await tester.pump();

      expect(_rows(), findsOneWidget);
    });

    testWidgets('collapsing keeps a row partly visible after 100 ms', (
      tester,
    ) async {
      final state = ValueNotifier(_State([_item('A')]));
      await _pumpSection(tester, state);
      final fullHeight = _revealedRowHeight(tester);

      state.value = _State([_item('A')], isExpanded: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(_revealedRowHeight(tester), lessThan(fullHeight));
      expect(_revealedRowHeight(tester), greaterThan(0));

      await tester.pumpAndSettle();

      expect(_rows(), findsNothing);
    });

    testWidgets('hides when the last checked item leaves', (tester) async {
      final state = ValueNotifier(_State([_item('A')]));
      await _pumpSection(tester, state);
      expect(_sectionExtent(tester), greaterThan(0));

      state.value = const _State([]);
      await tester.pumpAndSettle(_shortDuration);

      expect(_sectionExtent(tester), 0);
    });

    testWidgets('collapsed section disappears without a stale header when its '
        'only item is reopened', (tester) async {
      final state = ValueNotifier(_State([_item('A')], isExpanded: false));
      await _pumpSection(tester, state);
      expect(find.text('Abgehakt · 1'), findsOneWidget);

      state.value = const _State([], isExpanded: false);
      await tester.pumpAndSettle(_shortDuration);

      expect(_sectionExtent(tester), 0);
      expect(find.text('Abgehakt · 1'), findsNothing);
      expect(_rows(), findsNothing);
    });

    testWidgets('keeps the last count while the section hides', (tester) async {
      final state = ValueNotifier(_State([_item('A')]));
      await _pumpSection(tester, state);

      state.value = const _State([]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Abgehakt · 1', skipOffstage: false), findsOneWidget);
    });
  });
}
