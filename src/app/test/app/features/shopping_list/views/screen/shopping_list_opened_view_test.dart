import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/views/entry/shopping_entry_field.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_opened_view.dart';
import 'package:app/app/ui_kit/components/inputs/processing_indicator.dart';
import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';
import '../../../../../helpers/reduced_motion.dart';

ShoppingItem _item(
  String name, {
  MarketCategory category = MarketCategory.vegetables,
  bool checked = false,
}) => ShoppingItem(
  id: name,
  listId: 'list',
  name: name,
  quantity: null,
  unitKey: null,
  category: category,
  checked: checked,
  aiPending: false,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: null,
);

ShoppingItem _itemChangedAt(String name, int minute, {bool checked = true}) =>
    _item(
      name,
      checked: checked,
    ).copyWith(changedAt: DateTime.utc(2026).add(Duration(minutes: minute)));

List<MarketCategory> _orderStartingWith(List<MarketCategory> first) => [
  ...first,
  for (final category in MarketCategory.values)
    if (!first.contains(category)) category,
];

const _statusLine = SizedBox(height: 48, child: Text('Statuszeile'));

class _Host extends StatefulWidget {
  const _Host({
    required this.items,
    this.categoryOrder,
    this.pendingEntries = const [],
    this.header = const SizedBox.shrink(),
    this.onRefresh,
    super.key,
  });

  final RefreshCallback? onRefresh;
  final Widget header;
  final List<ShoppingItem> items;
  final List<MarketCategory>? categoryOrder;
  final List<PendingShoppingEntry> pendingEntries;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late var _items = widget.items;
  var _changes = 0;

  @override
  void didUpdateWidget(_Host oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.items, oldWidget.items)) {
      _items = widget.items;
    }
  }

  void _toggle(ShoppingItem item) => setState(() {
    _changes++;
    _items = [
      for (final candidate in _items)
        if (candidate.id == item.id)
          candidate.copyWith(
            checked: !candidate.checked,
            changedAt: DateTime.utc(2026).add(Duration(minutes: _changes)),
          )
        else
          candidate,
    ];
  });

  @override
  Widget build(BuildContext context) => ShoppingListOpenedView(
    header: widget.header,
    statusLine: _statusLine,
    state: buildShoppingListScreenState(
      lists: const [
        ShoppingListSummary(
          id: 'list',
          name: 'Liste',
          openItemCount: 0,
          itemCount: 0,
          isOwned: true,
          isShared: false,
        ),
      ],
      openedListId: 'list',
      items: _items,
      categoryOrder: widget.categoryOrder ?? MarketCategory.values,
      checkedExpanded: true,
      collapsedCategories: const {},
      heldItemIds: const {},
    ) as ShoppingListScreenOpened,
    pendingEntries: widget.pendingEntries,
    entryPlaceholder: 'z. B. 2 l Milch',
    onSubmitEntry: (_) {},
    itemActions: (
      onToggleChecked: _toggle,
      onOpenMenu: (_) {},
      onEdit: (_) {},
      onDelete: (_) async => false,
    ),
    onToggleCategory: (_) {},
    onToggleCheckedSection: () {},
    onClearChecked: () {},
    onRefresh: widget.onRefresh ?? () async {},
  );
}

Finder _checkCircleOf(String name) => find.descendant(
  of: find.ancestor(
    of: find.text(name),
    matching: find.byType(ShoppingItemRow),
  ),
  matching: find.byType(CheckCircle),
);

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  group('ShoppingListOpenedView', () {
    testWidgets('only categories with open items show a header', (
      tester,
    ) async {
      await pumpView(
        tester,
        _Host(
          items: [
            _item('Karotte'),
            _item('Joghurt', category: MarketCategory.dairy),
          ],
        ),
      );

      expect(find.text('Gemüse · 1').hitTestable(), findsOneWidget);
      expect(find.text('Milchprodukte · 1').hitTestable(), findsOneWidget);
      expect(find.textContaining('Früchte').hitTestable(), findsNothing);
    });

    testWidgets('the headers follow the category order of the state', (
      tester,
    ) async {
      final items = [
        _item('Karotte'),
        _item('Joghurt', category: MarketCategory.dairy),
      ];
      await pumpView(tester, _Host(items: items));
      expect(
        _top(tester, 'Gemüse · 1'),
        lessThan(_top(tester, 'Milchprodukte · 1')),
      );

      await pumpView(
        tester,
        _Host(
          key: UniqueKey(),
          items: items,
          categoryOrder: _orderStartingWith([
            MarketCategory.dairy,
            MarketCategory.vegetables,
          ]),
        ),
      );
      expect(
        _top(tester, 'Milchprodukte · 1'),
        lessThan(_top(tester, 'Gemüse · 1')),
      );
    });

    testWidgets('the checked section lies below the last category header', (
      tester,
    ) async {
      await pumpView(
        tester,
        _Host(
          items: [
            _item('Karotte'),
            _item('Joghurt', category: MarketCategory.dairy),
            _item('Brot', category: MarketCategory.bakery, checked: true),
          ],
        ),
      );

      expect(
        _top(tester, 'Abgehakt · 1'),
        greaterThan(_top(tester, 'Milchprodukte · 1')),
      );
    });

    testWidgets('a list without items shows the empty message', (tester) async {
      await pumpView(tester, const _Host(items: []));

      expect(find.text('Noch nichts auf der Liste'), findsOneWidget);
    });

    testWidgets(
      'only checked items show the notice with the action to remove them above the checked section',
      (tester) async {
        await pumpView(
          tester,
          _Host(
            items: [
              _item('Brot', category: MarketCategory.bakery, checked: true),
              _item('Milch', category: MarketCategory.dairy, checked: true),
            ],
          ),
        );

        expect(find.text('Alles erledigt'), findsOneWidget);
        expect(find.text('Abgehakte entfernen'), findsOneWidget);
        expect(find.text('Noch nichts auf der Liste'), findsNothing);
        expect(
          _top(tester, 'Alles erledigt'),
          lessThan(_top(tester, 'Abgehakt · 2')),
        );
      },
    );

    testWidgets(
      'the notice starts a gap below the opaque background of the entry field',
      (tester) async {
        await pumpView(tester, _Host(items: [_item('Milch', checked: true)]));

        final entryFieldBackground = find
            .ancestor(
              of: find.byType(ShoppingEntryField),
              matching: find.byType(Material),
            )
            .first;

        expect(
          tester.getTopLeft(find.byType(InlineNotice)).dy -
              tester.getBottomLeft(entryFieldBackground).dy,
          AppSpacing.space4,
        );
      },
    );

    testWidgets(
      'one open item shows neither the empty message nor the notice with its action',
      (tester) async {
        await pumpView(
          tester,
          _Host(items: [_item('Karotte'), _item('Milch', checked: true)]),
        );

        expect(find.text('Noch nichts auf der Liste'), findsNothing);
        expect(find.text('Alles erledigt'), findsNothing);
        expect(find.text('Abgehakte entfernen'), findsNothing);
      },
    );

    testWidgets('under reduced motion checking moves the item in one frame', (
      tester,
    ) async {
      disableAnimations(tester);
      await pumpView(
        tester,
        _Host(
          items: [
            _item('Karotte'),
            _item('Joghurt', category: MarketCategory.dairy),
          ],
        ),
      );

      await tester.tap(_checkCircleOf('Karotte'));
      await tester.pump();

      expect(find.textContaining('Gemüse').hitTestable(), findsNothing);
      expect(find.text('Abgehakt · 1'), findsOneWidget);
      expect(
        _top(tester, 'Karotte'),
        greaterThan(_top(tester, 'Abgehakt · 1')),
      );
    });

    testWidgets('with animations the leaving row already shows the check', (
      tester,
    ) async {
      await pumpView(
        tester,
        _Host(
          items: [
            _item('Karotte'),
            _item('Joghurt', category: MarketCategory.dairy),
          ],
        ),
      );

      await tester.tap(_checkCircleOf('Karotte'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.descendant(
          of: find.byKey(const ValueKey(MarketCategory.vegetables)),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.label == 'Karotte wieder öffnen',
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('quick successive checks move every item exactly once', (
      tester,
    ) async {
      await pumpView(
        tester,
        _Host(
          items: [
            _item('Karotte'),
            _item('Zucchini'),
            _item('Spinat'),
            _item('Joghurt', category: MarketCategory.dairy),
          ],
        ),
      );

      for (final name in ['Karotte', 'Zucchini', 'Spinat']) {
        await tester.tap(_checkCircleOf(name));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();

      for (final name in ['Karotte', 'Zucchini', 'Spinat']) {
        expect(find.text(name), findsOneWidget);
        expect(_top(tester, name), greaterThan(_top(tester, 'Abgehakt · 3')));
      }
      expect(find.textContaining('Gemüse').hitTestable(), findsNothing);
    });

    testWidgets(
      'quick changes in the checked section keep every item once in order',
      (tester) async {
        final steps = [
          [
            _itemChangedAt('Karotte', 3),
            _itemChangedAt('Zucchini', 2),
            _itemChangedAt('Spinat', 1),
          ],
          [
            _itemChangedAt('Karotte', 4, checked: false),
            _itemChangedAt('Zucchini', 2),
            _itemChangedAt('Spinat', 1),
          ],
          [
            _itemChangedAt('Karotte', 6),
            _itemChangedAt('Zucchini', 2),
            _itemChangedAt('Spinat', 5),
          ],
          [
            _itemChangedAt('Karotte', 8),
            _itemChangedAt('Zucchini', 9),
            _itemChangedAt('Spinat', 7, checked: false),
          ],
          [
            _itemChangedAt('Karotte', 8),
            _itemChangedAt('Zucchini', 9),
            _itemChangedAt('Spinat', 10),
          ],
        ];
        await pumpView(tester, _Host(items: steps.first));

        for (final step in steps.skip(1)) {
          await pumpView(tester, _Host(items: step));
          await tester.pump(const Duration(milliseconds: 60));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final name in ['Karotte', 'Zucchini', 'Spinat']) {
          expect(find.text(name), findsOneWidget);
        }
        expect(
          _top(tester, 'Spinat'),
          greaterThan(_top(tester, 'Abgehakt · 3')),
        );
        expect(_top(tester, 'Zucchini'), greaterThan(_top(tester, 'Spinat')));
        expect(_top(tester, 'Karotte'), greaterThan(_top(tester, 'Zucchini')));
      },
    );

    testWidgets('a waiting entry on an empty list shows the turning circle and '
        'the announcement', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpView(
        tester,
        const _Host(
          items: [],
          pendingEntries: [
            PendingShoppingEntry(id: 'milk', listId: 'list', text: 'Milch'),
          ],
        ),
      );

      expect(find.byType(ProcessingIndicator), findsOneWidget);
      expect(
        find.semantics
            .byLabel('„Milch“ wird verarbeitet')
            .evaluate()
            .where((node) => isSemantics(isLiveRegion: true).matches(node, {})),
        isNotEmpty,
      );
      handle.dispose();
    });

    testWidgets('the entry field keeps a gap to the status line, and only the '
        'line stays at the top once the list scrolls the header and the field '
        'away', (tester) async {
      await pumpView(
        tester,
        _Host(
          header: const SizedBox(height: 80),
          items: [for (var index = 0; index < 24; index++) _item('A$index')],
        ),
      );
      final statusLine = find.byWidget(_statusLine);
      double topInList(Finder finder) =>
          tester.getTopLeft(finder).dy -
          tester.getTopLeft(find.byType(CustomScrollView)).dy;
      expect(topInList(statusLine), 80);
      expect(
        topInList(find.byType(ShoppingEntryField)),
        80 + 48 + AppSpacing.space4,
      );

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(topInList(statusLine), 0);
      expect(find.byType(ShoppingEntryField).hitTestable(), findsNothing);
      expect(find.text('A0'), findsNothing);
    });

    testWidgets('pulling down calls onRefresh once', (tester) async {
      var refreshCount = 0;
      await pumpView(
        tester,
        _Host(items: [_item('Karotte')], onRefresh: () async => refreshCount++),
      );

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();

      expect(refreshCount, 1);
    });

    group('with 1,000 items', () {
      const itemCount = 1000;
      const maximumDrags = 80;

      int builtRows(WidgetTester tester) => tester
          .widgetList(find.byType(ShoppingItemRow, skipOffstage: false))
          .length;

      testWidgets(
        'only a bounded number of open rows is built before and after scrolling to the end',
        (tester) async {
          final items = [
            for (var index = 0; index < itemCount; index++)
              _item(
                'Artikel $index',
                category:
                    MarketCategory.values[index % MarketCategory.values.length],
              ),
          ];
          await pumpView(tester, _Host(items: items));
          expect(builtRows(tester), lessThan(60));

          final lastItem = find.text(
            items
                .lastWhere(
                  (item) => item.category == MarketCategory.values.last,
                )
                .name,
          );
          var drags = 0;
          while (lastItem.evaluate().isEmpty && drags < maximumDrags) {
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -3000),
            );
            await tester.pump();
            drags++;
          }

          expect(lastItem, findsOneWidget);
          expect(builtRows(tester), lessThan(60));
        },
      );

      testWidgets(
        'only a bounded number of checked rows is built with the checked section expanded',
        (tester) async {
          await pumpView(
            tester,
            _Host(
              items: [
                for (var index = 0; index < itemCount; index++)
                  _itemChangedAt('Artikel $index', index),
              ],
            ),
          );

          expect(find.text('Abgehakt · $itemCount'), findsOneWidget);
          expect(builtRows(tester), greaterThan(0));
          expect(builtRows(tester), lessThan(60));
        },
      );
    });
  });
}
