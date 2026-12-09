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
        ShoppingListLimit.itemsPerList: limits.itemsPerList,
        ShoppingListLimit.itemNameTooLong: limits.itemName,
        ShoppingListLimit.listNameTooLong: limits.listName,
        ShoppingListLimit.quantityOutOfRange: limits.quantity,
        ShoppingListLimit.listsPerAccount: limits.listsPerAccount,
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
        english.shoppingList.limits.itemsPerList,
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
