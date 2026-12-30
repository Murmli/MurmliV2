import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_list_limit.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/views/feedback/shopping_write_message.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final german = AppLocale.de.buildSync();
  late Translations english;

  setUpAll(() async {
    english = await AppLocale.en.build();
  });

  final limits = german.shoppingList.limits;

  group('shoppingWriteMessage', () {
    test('each limit with a sentence of its own maps to that sentence', () {
      final expectedMessages = {
        ShoppingListLimit.itemsPerList: limits.itemsPerList(
          max: maxItemsPerList,
        ),
        ShoppingListLimit.itemNameTooLong: limits.itemName(
          max: maxItemNameLength,
        ),
        ShoppingListLimit.listNameTooLong: limits.listName(
          max: maxListNameLength,
        ),
        ShoppingListLimit.quantityOutOfRange: limits.quantity(max: maxQuantity),
        ShoppingListLimit.listsPerAccount: limits.listsPerAccount(
          max: maxOwnListsPerAccount,
        ),
      };

      for (final entry in expectedMessages.entries) {
        expect(
          shoppingWriteMessage(
            german,
            ShoppingWriteResult.limitExceeded(entry.key),
          ),
          entry.value,
          reason: entry.key.name,
        );
      }
    });

    test(
      'the empty names and an invalid value map to the generic sentence',
      () {
        for (final limit in [
          ShoppingListLimit.itemNameEmpty,
          ShoppingListLimit.listNameEmpty,
          ShoppingListLimit.invalidValue,
        ]) {
          expect(
            shoppingWriteMessage(
              german,
              ShoppingWriteResult.limitExceeded(limit),
            ),
            limits.generic,
            reason: limit.name,
          );
        }
      },
    );

    test('a full list in English gives the English sentence', () {
      expect(
        shoppingWriteMessage(
          english,
          const ShoppingWriteResult.limitExceeded(
            ShoppingListLimit.itemsPerList,
          ),
        ),
        english.shoppingList.limits.itemsPerList(max: maxItemsPerList),
      );
    });

    test('the quantity limit is shown with the grouping of the locale', () {
      const result = ShoppingWriteResult.limitExceeded(
        ShoppingListLimit.quantityOutOfRange,
      );

      expect(shoppingWriteMessage(german, result), contains('999.999,999'));
      expect(shoppingWriteMessage(english, result), contains('999,999.999'));
    });

    test('a list that belongs to someone else by now says so', () {
      expect(
        shoppingWriteMessage(german, const ShoppingWriteResult.notOwned()),
        german.shoppingList.sharing.members.ended.notOwner.message,
      );
    });

    test('a written, not ready or unavailable result stays silent', () {
      for (final result in const [
        ShoppingWriteResult.written(),
        ShoppingWriteResult.notReady(),
        ShoppingWriteResult.listUnavailable(),
      ]) {
        expect(shoppingWriteMessage(german, result), isNull);
      }
    });
  });
}
