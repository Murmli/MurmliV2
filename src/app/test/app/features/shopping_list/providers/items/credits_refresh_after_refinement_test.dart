import 'dart:async';

import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/credits/credits_page.dart';
import 'package:app/app/features/credits/providers/credits_provider.dart';
import 'package:app/app/features/shopping_list/data/items/shopping_item_repository.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/providers/items/credits_refresh_after_refinement_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_category_order_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/fakes/http_client_adapter.dart';
import '../../../../../helpers/reduced_motion.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shared_list_tab.dart';
import '../../../../core/sync/sync_test_setup.dart';
import '../../../credits/credits_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show listId, serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

const _otherListId = 'list-b';

Map<String, Object?> _rawItem(String itemId, {bool isChecked = false}) =>
    serverItem(itemId, checked: isChecked, aiPending: true);

Map<String, Object?> _refinedItem(String itemId) =>
    serverItem(itemId, aiPending: false);

void main() {
  group('without any listening widget', () {
    late SyncTestHarness harness;
    late ShoppingItemRepository repository;
    late int creditRequestCount;
    late Answer answerCredits;

    Future<void> settle() => pumpEventQueue(times: 200);

    setUp(() async {
      harness = await SyncTestHarness.start(
        dataTypes: const [
          ShoppingListDataType(),
          ShoppingListItemDataType(),
          ShoppingCategoryOrderDataType(),
        ],
      );
      repository = harness.container.read(shoppingItemRepositoryProvider);
      answerCredits = (_) async => jsonResponse(creditsBody(balance: 12));
      harness.container
          .read(apiClientProvider)
          .httpClientAdapter = RecordingHttpClientAdapter(
        respond: (request) {
          if (request.uri.path == '/v1/credits') {
            creditRequestCount++;
            return answerCredits(request);
          }
          return harness.server.adapter.respond(request);
        },
      );
    });

    Future<void> startWith({
      List<Object?> items = const [],
      List<Object?> otherItems = const [],
    }) async {
      await harness.completeFirstRound(
        scopes: [
          listBlock(listId, 'Alpha', items: items),
          listBlock(_otherListId, 'Beta', items: otherItems),
        ],
      );
      harness.container
        ..read(creditsRefreshAfterRefinementProvider)
        ..read(currentCreditsProvider);
      await settle();
      creditRequestCount = 0;
    }

    Future<void> syncList(
      List<Object?> items, {
      String scopeId = listId,
    }) async {
      harness.server.answer(
        (_) => harness.response(
          token: 'later',
          scopes: [listBlock(scopeId, 'Alpha', items: items)],
        ),
      );
      expect(await harness.core.runRound(), roundOutcome);
      await settle();
    }

    test('a refined item fetches the credits once', () async {
      await startWith(items: [_rawItem('raw')]);

      await syncList([_refinedItem('raw')]);

      expect(creditRequestCount, 1);
    });

    test('every later refinement fetches the credits again', () async {
      await startWith(items: [_rawItem('first'), _rawItem('second')]);

      await syncList([_refinedItem('first'), _rawItem('second')]);
      expect(creditRequestCount, 1);
      await syncList([_refinedItem('first'), _refinedItem('second')]);

      expect(creditRequestCount, 2);
    });

    test('a raw item that becomes several fetches the credits once', () async {
      await startWith(items: [_rawItem('raw')]);

      await syncList([
        _refinedItem('raw'),
        _refinedItem('second'),
        _refinedItem('third'),
      ]);

      expect(creditRequestCount, 1);
    });

    test('several items refined in one round fetch the credits once', () async {
      await startWith(items: [_rawItem('first'), _rawItem('second')]);

      await syncList([_refinedItem('first'), _refinedItem('second')]);

      expect(creditRequestCount, 1);
    });

    test(
      'refinements during a running request cause exactly one more',
      () async {
        await startWith(
          items: [_rawItem('first'), _rawItem('second'), _rawItem('third')],
        );
        final pending = Completer<void>();
        answerCredits = (_) async {
          await pending.future;
          return jsonResponse(creditsBody(balance: 5));
        };

        await syncList([
          _refinedItem('first'),
          _rawItem('second'),
          _rawItem('third'),
        ]);
        await syncList([
          _refinedItem('first'),
          _refinedItem('second'),
          _rawItem('third'),
        ]);
        await syncList([
          _refinedItem('first'),
          _refinedItem('second'),
          _refinedItem('third'),
        ]);
        expect(creditRequestCount, 1);
        pending.complete();
        await settle();

        expect(creditRequestCount, 2);
      },
    );

    test('an item of a list that is not opened fetches the credits', () async {
      await startWith(
        items: [_rawItem('raw')],
        otherItems: [_rawItem('other')],
      );

      await syncList([_refinedItem('other')], scopeId: _otherListId);

      expect(creditRequestCount, 1);
    });

    for (final (description, itemsAfter) in [
      ('a new raw item', [_rawItem('raw'), _rawItem('new')]),
      ('a new item that is not raw', [_rawItem('raw'), _refinedItem('new')]),
      ('a raw item the server deleted', <Object?>[]),
      ('a raw item in a rewritten list', [_rawItem('raw')]),
    ]) {
      test('$description does not fetch the credits', () async {
        await startWith(items: [_rawItem('raw')]);

        await syncList(itemsAfter);

        expect(creditRequestCount, 0);
      });
    }

    test('renaming a checked raw item and taking back its deletion do not '
        'fetch the credits', () async {
      await startWith(items: [_rawItem('raw', isChecked: true)]);
      final item = (await repository.watchItems(listId).first).single;

      await repository.updateItem(
        item,
        const ShoppingItemEdit(
          name: 'Oat milk',
          quantity: null,
          unitKey: null,
          category: MarketCategory.dairy,
        ),
      );
      await settle();
      final held = await repository.deleteItems([
        'raw',
      ], hold: const Duration(minutes: 1));
      await settle();
      expect(await repository.withdraw(held), isTrue);
      await settle();

      expect(creditRequestCount, 0);
    });

    Future<void> storeRefinedItem(String itemId) =>
        const ShoppingListItemDataType().writeServerRecord(
          harness.database,
          scopeId: listId,
          recordId: itemId,
          fields: _refinedItem(itemId)['fields']! as Map<String, Object?>,
        );

    test('signing out with a raw item and signing in with another account that '
        'has it refined does not fetch the credits', () async {
      await startWith(items: [_rawItem('shared')]);

      await harness.core.adoptAccount(null);
      await harness.core.adoptAccount('other-account');
      await storeRefinedItem('shared');
      await settle();

      expect(creditRequestCount, 0);
    });

    test('items of two accounts are not compared when the empty state between '
        'them is skipped', () async {
      await startWith(items: [_rawItem('shared')]);

      final database = harness.database;
      await database.transaction(() async {
        await database
            .update(database.syncStates)
            .write(
              const SyncStatesCompanion(accountId: Value('other-account')),
            );
        await storeRefinedItem('shared');
      });
      await settle();

      expect(creditRequestCount, 0);
    });
  });

  testWidgets('an item refined while the credits page covers the list shows '
      'the new balance there', (tester) async {
    disableAnimations(tester);
    final server = FakeInvitationServer();
    final container = await openSharedListTab(
      tester,
      server,
      scopes: [
        listBlock(listId, 'Wocheneinkauf', items: [_rawItem('raw')]),
      ],
      listId: listId,
    );
    var balance = 12;
    var creditRequestCount = 0;
    recordAuthenticationRequests(
      container,
      respondFromApi: (RequestOptions request) async {
        if (request.uri.path == '/v1/credits') {
          creditRequestCount++;
          return jsonResponse(creditsBody(balance: balance));
        }
        return server.respond(request);
      },
    );
    container.read(creditsRefreshAfterRefinementProvider);
    unawaited(container.read(appRouterProvider).push(const CreditsRoute()));
    await settleJoining(tester);
    Finder onCreditsPage(String text) => find.descendant(
      of: find.byType(CreditsPage),
      matching: find.text(text),
    );
    expect(onCreditsPage('12'), findsOneWidget);
    creditRequestCount = 0;

    balance = 9;
    server.scopes = [
      listBlock(listId, 'Wocheneinkauf', items: [_refinedItem('raw')]),
    ];
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleJoining(tester);

    expect(creditRequestCount, 1);
    expect(onCreditsPage('9'), findsOneWidget);
  });
}
