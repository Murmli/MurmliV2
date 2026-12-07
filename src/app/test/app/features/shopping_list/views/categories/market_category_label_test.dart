import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/categories/market_category_label.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final german = AppLocale.de.buildSync();
  late final Translations english;

  setUpAll(() async {
    english = await AppLocale.en.build();
  });

  group('marketCategoryLabel', () {
    test('names categories in the language of the translations', () {
      expect(marketCategoryLabel(german, MarketCategory.vegetables), 'Gemüse');
      expect(
        marketCategoryLabel(german, MarketCategory.grainsAndPasta),
        'Pasta, Reis & Getreide',
      );
      expect(
        marketCategoryLabel(english, MarketCategory.vegetables),
        'Vegetables',
      );
    });

    test('gives every category its own name in each language', () {
      for (final translations in [german, english]) {
        final names = {
          for (final category in MarketCategory.values)
            marketCategoryLabel(translations, category),
        };

        expect(names, hasLength(MarketCategory.values.length));
        expect(names, isNot(contains('')));
      }
    });
  });
}
