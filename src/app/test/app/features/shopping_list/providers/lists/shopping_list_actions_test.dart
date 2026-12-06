import 'dart:convert';

import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_actions_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;
import '../screen/shopping_list_screen_state_provider_test.dart'
    show startHarness;

void main() {
  late SyncTestHarness harness;
  late ShoppingListActions actions;

  setUp(() async {
    harness = await startHarness();
    actions = harness.container.read(shoppingListActionsProvider);
  });

  Future<void> completeFirstRoundWithTwoLists() async {
    await harness.completeFirstRound(
      scopes: [listBlock('list-a', 'Alpha'), listBlock('list-b', 'Beta')],
    );
    await pumpEventQueue();
  }

  String? openedListId() =>
      harness.container.read(openedShoppingListProvider).listId;

  group('rename', () {
    test('of the opened list renames it and keeps it opened', () async {
      await completeFirstRoundWithTwoLists();
      expect(openedListId(), 'list-a');

      final result = await actions.rename('list-a', 'Wochenmarkt');
      await pumpEventQueue();

      expect(result, const ShoppingWriteResult.written());
      final command = (await harness.readCommands()).single;
      expect(command.recordId, 'list-a');
      expect(jsonDecode(command.fields!), {'name': 'Wochenmarkt'});
      expect(openedListId(), 'list-a');
    });

    test(
      'of another list renames that list and keeps the opened list',
      () async {
        await completeFirstRoundWithTwoLists();

        final result = await actions.rename('list-b', 'Neu');
        await pumpEventQueue();

        expect(result, const ShoppingWriteResult.written());
        final command = (await harness.readCommands()).single;
        expect(command.recordId, 'list-b');
        expect(openedListId(), 'list-a');
      },
    );

    test('with a name of only whitespace returns listNameEmpty and writes '
        'nothing', () async {
      await completeFirstRoundWithTwoLists();

      final result = await actions.rename('list-a', '  ');

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(
          ShoppingListLimit.listNameEmpty,
        ),
      );
      expect(await harness.readCommands(), isEmpty);
    });

    test('with 101 UTF-16 units after trimming returns listNameTooLong and '
        'writes nothing', () async {
      await completeFirstRoundWithTwoLists();

      final result = await actions.rename('list-a', ' ${'x' * 101} ');

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(
          ShoppingListLimit.listNameTooLong,
        ),
      );
      expect(await harness.readCommands(), isEmpty);
    });

    test('before the first sync returns notReady and writes nothing', () async {
      final result = await actions.rename('list-a', 'Neu');

      expect(result, const ShoppingWriteResult.notReady());
      expect(await harness.readCommands(), isEmpty);
    });
  });
}
