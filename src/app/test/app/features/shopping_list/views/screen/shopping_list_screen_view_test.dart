import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_projection.dart';
import 'package:app/app/features/shopping_list/models/screen/shopping_list_screen_state.dart';
import 'package:app/app/features/shopping_list/views/entry/shopping_entry_field.dart';
import 'package:app/app/features/shopping_list/views/screen/shopping_list_screen_view.dart';
import 'package:app/app/ui_kit/components/lists/placeholder_rows.dart';
import 'package:app/app/ui_kit/components/navigation/scroll_away_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

const _loadingTitle = 'Deine Liste wird geladen …';
const _offlineTitle = 'Noch keine Verbindung';
const _offlineSentence = 'Sobald du online bist, erscheint deine Liste.';

ShoppingListScreenState _openedState() {
  final item = ShoppingItem(
    id: 'carrot',
    listId: 'list',
    name: 'Karotte',
    quantity: null,
    unitKey: null,
    category: MarketCategory.vegetables,
    checked: false,
    aiPending: false,
    language: 'de',
    createdAt: DateTime.utc(2026),
    changedAt: DateTime.utc(2026),
    changedBy: null,
    recipeLink: null,
  );
  return buildShoppingListScreenState(
    lists: const [
      ShoppingListSummary(
        id: 'list',
        name: 'Liste',
        openItemCount: 1,
        itemCount: 1,
        isOwned: true,
        isShared: false,
      ),
    ],
    openedListId: 'list',
    items: [item],
    categoryOrder: MarketCategory.values,
    checkedExpanded: false,
    collapsedCategories: const {},
    heldItemIds: const {},
  );
}

Widget _view(
  ShoppingListScreenState state, {
  bool isOffline = false,
  List<PendingShoppingEntry> pendingEntries = const [],
  VoidCallback? onCreateList,
  Widget header = const SizedBox.shrink(),
}) => ShoppingListScreenView(
  state: state,
  header: header,
  statusLine: const Text('Statuszeile'),
  pendingEntries: pendingEntries,
  entryPlaceholder: 'z. B. 2 l Milch',
  isOffline: isOffline,
  onCreateList: onCreateList ?? () {},
  onSubmitEntry: (_) {},
  itemActions: (
    onToggleChecked: (_) {},
    onOpenMenu: (_) {},
    onEdit: (_) {},
    onDelete: (_) async => false,
  ),
  onToggleCategory: (_) {},
  onToggleCheckedSection: () {},
  onClearChecked: () {},
  onRefresh: () async {},
);

void main() {
  group('ShoppingListScreenView', () {
    testWidgets('loading online announces the title without entry field, '
        'spinner and offline sentence', (tester) async {
      await pumpView(tester, _view(const ShoppingListScreenLoading()));

      expect(find.bySemanticsLabel(_loadingTitle), findsOneWidget);
      expect(find.text(_offlineSentence), findsNothing);
      expect(find.byType(ShoppingEntryField), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('loading offline shows the title and the offline sentence', (
      tester,
    ) async {
      await pumpView(
        tester,
        _view(const ShoppingListScreenLoading(), isOffline: true),
      );

      expect(find.text(_offlineTitle), findsOneWidget);
      expect(find.text(_offlineSentence), findsOneWidget);
      expect(find.byType(ShoppingEntryField), findsNothing);
    });

    testWidgets('no list offers one action that creates a list once', (
      tester,
    ) async {
      var created = 0;
      await pumpView(
        tester,
        _view(const ShoppingListScreenNoList(), onCreateList: () => created++),
      );

      expect(find.text('Du hast gerade keine Einkaufsliste'), findsOneWidget);
      expect(find.text('Leg eine neue Liste an.'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(find.byType(ShoppingEntryField), findsNothing);

      await tester.tap(find.text('Liste anlegen'));

      expect(created, 1);
    });

    testWidgets('opened shows the entry field and its items', (tester) async {
      await pumpView(tester, _view(_openedState()));

      expect(find.byType(ShoppingEntryField), findsOneWidget);
      expect(find.text('Karotte'), findsOneWidget);
      expect(find.text(_loadingTitle), findsNothing);
      expect(find.text('Liste anlegen'), findsNothing);
    });

    testWidgets('the header is fixed above the loading and no-list views, '
        'which have no status line, and in the first sliver of an opened list '
        'above the status line and the entry field', (tester) async {
      const header = Text('Kopf');
      Finder scrollable() => find.ancestor(
        of: find.text('Kopf'),
        matching: find.byType(Scrollable),
      );

      await pumpView(
        tester,
        _view(const ShoppingListScreenLoading(), header: header),
      );
      expect(scrollable(), findsNothing);
      expect(
        tester.getBottomLeft(find.text('Kopf')).dy,
        lessThan(tester.getTopLeft(find.byType(PlaceholderRows)).dy),
      );
      expect(find.text('Statuszeile'), findsNothing);

      await pumpView(
        tester,
        _view(const ShoppingListScreenNoList(), header: header),
      );
      expect(scrollable(), findsNothing);
      expect(
        tester.getBottomLeft(find.text('Kopf')).dy,
        lessThan(tester.getTopLeft(find.text('Liste anlegen')).dy),
      );
      expect(find.text('Statuszeile'), findsNothing);

      await pumpView(tester, _view(_openedState(), header: header));
      expect(
        find.ancestor(
          of: find.text('Kopf'),
          matching: find.byType(ScrollAwayHeader),
        ),
        findsOneWidget,
      );
      expect(
        tester.getBottomLeft(find.text('Kopf')).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('Statuszeile')).dy),
      );
      expect(
        tester.getBottomLeft(find.text('Statuszeile')).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byType(ShoppingEntryField)).dy,
        ),
      );
    });
  });
}
