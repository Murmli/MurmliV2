import 'dart:convert';

import 'package:app/app/core/build_mode/debug_build_provider.dart';
import 'package:app/app/core/flavor/app_endpoints.dart';
import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:app/app/core/localization/effective_language_code_provider.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_sample_items_provider.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_data_type.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/misc.dart' show ProviderException;

import '../../../../core/sync/sync_test_setup.dart';
import '../../data/items/drift_shopping_item_repository_test.dart'
    show serverItem;
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

void main() {
  Future<SyncTestHarness> startWithItems(int count) async {
    final harness = await SyncTestHarness.start(
      dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
    );
    await harness.completeFirstRound(
      scopes: [
        listBlock(
          'list-a',
          'Alpha',
          items: [
            for (var index = 0; index < count; index++)
              serverItem('item-$index'),
          ],
        ),
      ],
    );
    await pumpEventQueue();
    return harness;
  }

  ShoppingSampleItems sampleItemsOf(SyncTestHarness harness) =>
      harness.container.read(shoppingSampleItemsProvider);

  Future<List<Map<String, Object?>>> createdFieldsOf(
    SyncTestHarness harness,
  ) async => [
    for (final command in await harness.readCommands())
      if (command.kind == 'create')
        jsonDecode(command.fields!) as Map<String, Object?>,
  ];

  group('addSamples', () {
    test('queues 16 creates and 2 checked commands and returns written, in '
        'the language of the app', () async {
      await LocaleSettings.setLocale(AppLocale.en);
      addTearDown(() => LocaleSettings.setLocale(AppLocale.de));
      final harness = await startWithItems(0);
      final translations = AppLocale.en.buildSync();
      expect(
        harness.container.read(effectiveLanguageCodeProvider),
        translations.$meta.locale.languageCode,
      );

      final result = await sampleItemsOf(harness)
          .addSamples('list-a', translations);

      expect(result, const ShoppingWriteResult.written());
      final commands = await harness.readCommands();
      expect(commands, hasLength(18));
      final created = await createdFieldsOf(harness);
      expect(created, hasLength(16));
      expect(created, everyElement(isNot(contains('freeText'))));
      expect(created.first, containsPair('name', 'Bell peppers'));
      expect(created.map((fields) => fields['language']).toSet(), {'en'});
      final checkedCommands = commands.where(
        (command) => command.kind == 'setFields',
      );
      expect([
        for (final command in checkedCommands) jsonDecode(command.fields!),
      ], everyElement({'checked': true}));
      expect(checkedCommands, hasLength(2));
    });

    test('at 990 items returns itemsPerList and writes nothing', () async {
      final harness = await startWithItems(990);

      final result = await sampleItemsOf(harness)
          .addSamples('list-a', await AppLocale.en.build());

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemsPerList),
      );
      expect(await harness.readCommands(), isEmpty);
      final items = await harness.container
          .read(shoppingItemRepositoryProvider)
          .watchItems('list-a')
          .first;
      expect(items, hasLength(990));
    });
  });

  group('fill', () {
    test('at 10 items adds 990 items and returns written', () async {
      final harness = await startWithItems(10);

      final result = await sampleItemsOf(harness)
          .fill('list-a', AppLocale.de.buildSync());

      expect(result, const ShoppingWriteResult.written());
      final items = await harness.container
          .read(shoppingItemRepositoryProvider)
          .watchItems('list-a')
          .first;
      expect(items, hasLength(1000));
      expect(await createdFieldsOf(harness), hasLength(990));
      final checkedCommands = (await harness.readCommands()).where(
        (command) => command.kind == 'setFields',
      );
      expect(checkedCommands, hasLength(50));
    });

    test('at 1000 items returns itemsPerList and queues nothing', () async {
      final harness = await startWithItems(1000);

      final result = await sampleItemsOf(harness)
          .fill('list-a', AppLocale.de.buildSync());

      expect(
        result,
        const ShoppingWriteResult.limitExceeded(ShoppingListLimit.itemsPerList),
      );
      expect(await harness.readCommands(), isEmpty);
    });
  });

  test(
    'with the debug tools off, obtaining the writer throws a StateError',
    () async {
      final harness = await SyncTestHarness.start(
        dataTypes: const [ShoppingListDataType(), ShoppingListItemDataType()],
        overrides: [
          debugBuildProvider.overrideWithValue(false),
          flavorProvider.overrideWithValue(Flavor.production),
          appEndpointsProvider.overrideWithValue(
            AppEndpoints.of(Flavor.development, TargetPlatform.android),
          ),
        ],
      );

      expect(
        () => harness.container.read(shoppingSampleItemsProvider),
        throwsA(
          isA<ProviderException>().having(
            (exception) => exception.exception,
            'exception',
            isA<StateError>(),
          ),
        ),
      );
    },
  );
}
