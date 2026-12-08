import 'package:app/app/features/shopping_list/views/lists/shopping_list_name.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final german = AppLocale.de.buildSync();
  late final Translations english;

  setUpAll(() async {
    english = await AppLocale.en.build();
  });

  group('shoppingListDisplayName', () {
    test('shows the default name for an unnamed list', () {
      expect(shoppingListDisplayName('', german), 'Einkaufsliste');
      expect(shoppingListDisplayName('', english), 'Shopping list');
    });

    test('shows the name of a named list unchanged', () {
      expect(shoppingListDisplayName('Wocheneinkauf', german), 'Wocheneinkauf');
      expect(
        shoppingListDisplayName('Wocheneinkauf', english),
        'Wocheneinkauf',
      );
    });
  });
}
