import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/shopping_list/providers/opened_shopping_list_provider.dart';

import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';
import '../../../../helpers/shopping_list.dart';

void main() {
  const account = Account(id: 'account');
  const drugstore = TestShoppingList(id: 'drugstore', name: 'Drogerie');
  const weekend = TestShoppingList(id: 'weekend', name: 'Wochenende');

  late AppDatabase database;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await storeShoppingList(database, weekend);
    await storeShoppingList(database, drugstore);
  });

  Future<String?> openedListIdAfterStart(
    SharedPreferencesWithCache preferences, {
    String? openListId,
  }) async {
    final container = createContainer(
      preferences,
      signedInAccount: account,
      database: database,
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      currentShoppingListIdProvider,
      (_, _) {},
    );
    await container.read(shoppingListsProvider.future);
    if (openListId != null) {
      await container
          .read(lastOpenedShoppingListIdProvider.notifier)
          .open(openListId);
    }
    return subscription.read();
  }

  test('after a restart the list opened last is open again', () async {
    await openedListIdAfterStart(
      await createPreferences(),
      openListId: weekend.id,
    );

    expect(await openedListIdAfterStart(await reopenPreferences()), weekend.id);
  });

  test('after a restart without the list opened last the first list by name '
      'is open', () async {
    final preferences = await createPreferences({
      PreferenceKeys.lastOpenedShoppingListId: 'deleted-list',
    });

    expect(await openedListIdAfterStart(preferences), drugstore.id);
  });
}
