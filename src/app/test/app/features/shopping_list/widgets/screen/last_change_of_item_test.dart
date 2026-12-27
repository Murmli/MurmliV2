import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

const _ben = (id: 'ben', name: 'Ben', state: 'active');
const _formerAnna = (id: 'anna', name: 'Anna', state: 'former');

void main() {
  final item = AppLocale.de.buildSync().shoppingList.item;
  final now = DateTime(2026, 2, 3, 18);
  final changedAt = DateTime(2026, 2, 3, 14, 5);

  final rowCircle = find.descendant(
    of: find.byType(ShoppingItemRow),
    matching: find.byType(PersonCircle),
  );

  /// Opens a list with the item Milch, which [changedBy] changed last.
  Future<ProviderContainer> openList(
    WidgetTester tester, {
    required List<({String id, String name, String state})> others,
    required String? changedBy,
  }) async {
    final container = await openShoppingListTabWithItems(
      tester,
      openNames: ['Milch'],
      checkedNames: [],
      clock: Clock.fixed(now),
    );
    final database = container.read(appDatabaseProvider);
    final listId = container.read(openedShoppingListProvider).listId!;
    await tester.runAsync(
      () => database.transaction(() async {
        for (final (:id, :name, :state) in [
          (id: 'own', name: 'Zoe', state: 'active'),
          ...others,
        ]) {
          await database
              .into(database.syncMembers)
              .insert(
                SyncMembersCompanion.insert(
                  scopeId: listId,
                  memberId: id,
                  name: name,
                  role: id == 'own' ? 'owner' : 'member',
                  state: state,
                  isOwn: id == 'own',
                ),
              );
        }
        await database
            .update(database.shoppingListItems)
            .write(
              ShoppingListItemsCompanion(
                changedAt: Value(changedAt.millisecondsSinceEpoch),
                changedBy: Value(changedBy),
              ),
            );
      }),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.text('Milch'));
    await tester.pumpAndSettle();
  }

  testWidgets('a change by another person shows the circle of the header in '
      'the row, and the menu names person and time', (tester) async {
    await openList(tester, others: [_formerAnna, _ben], changedBy: 'ben');

    final headerCircle = tester.widget<PersonCircle>(
      find
          .descendant(
            of: find.byType(ShoppingListMemberCircles),
            matching: find.byType(PersonCircle),
          )
          .first,
    );
    final circle = tester.widget<PersonCircle>(rowCircle);
    expect((headerCircle.name, circle.name), ('Ben', 'Ben'));
    expect(circle.color, isNotNull);
    expect(circle.color, headerCircle.color);

    await openMenu(tester);

    expect(
      find.text(
        item.lastChange.today(
          change: item.lastChange.by(name: 'Ben'),
          time: changedAt,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a former member keeps circle and name while the list is '
      'shared', (tester) async {
    await openList(tester, others: [_formerAnna, _ben], changedBy: 'anna');

    expect(tester.widget<PersonCircle>(rowCircle).name, 'Anna');

    await openMenu(tester);

    expect(
      find.textContaining(item.lastChange.by(name: 'Anna')),
      findsOneWidget,
    );
  });

  testWidgets('an own change removes the circle at once without a network', (
    tester,
  ) async {
    await openList(tester, others: [_ben], changedBy: 'ben');
    expect(rowCircle, findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Milch abhaken'));
    await settleShoppingWrite(tester, advanceTime: false);

    expect(find.text('Milch'), findsOneWidget);
    expect(rowCircle, findsNothing);
  });

  testWidgets('undoing a deletion brings the circle of the other person '
      'back', (tester) async {
    await openList(tester, others: [_ben], changedBy: 'ben');

    await swipeAwayShoppingItem(tester, 'Milch');
    expect(find.byType(ShoppingItemRow), findsNothing);
    await undoShoppingDeletion(tester);
    await tester.pumpAndSettle();

    expect(tester.widget<PersonCircle>(rowCircle).name, 'Ben');
  });

  testWidgets('an own last change shows no circle, and the menu says it was '
      'you', (tester) async {
    await openList(tester, others: [_ben], changedBy: 'own');

    expect(rowCircle, findsNothing);

    await openMenu(tester);

    expect(find.textContaining(item.lastChange.byYou), findsOneWidget);
  });

  for (final (description, others, changedBy) in [
    ('without a person', [_ben], null),
    ('for an unknown member', [_ben], 'unknown'),
    ('when the others are only former members', [_formerAnna], 'anna'),
    (
      'of the own person in a list that is not shared',
      <({String id, String name, String state})>[],
      'own',
    ),
  ]) {
    testWidgets('$description neither row nor menu names anyone', (
      tester,
    ) async {
      await openList(tester, others: others, changedBy: changedBy);

      expect(rowCircle, findsNothing);

      await openMenu(tester);

      expect(find.text(item.edit), findsOneWidget);
      expect(find.textContaining('Zuletzt geändert'), findsNothing);
    });
  }
}
