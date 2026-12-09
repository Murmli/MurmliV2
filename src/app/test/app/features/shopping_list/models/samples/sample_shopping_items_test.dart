import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/samples/sample_shopping_items.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final germanSamples = sampleShoppingItems(
    AppLocale.de.buildSync(),
    recipeId: 'recipe-1',
  );

  test('German samples are the 16 items of the tag in order', () {
    expect(
      [for (final sample in germanSamples) sample.item.name],
      [
        'Paprika',
        'Zwiebeln',
        'Kartoffeln',
        'Äpfel',
        'Bananen',
        'Vollkornbrot',
        'Eier',
        'Sauerrahm',
        'Milch',
        'Rindergulasch',
        'Spaghetti',
        'Gehackte Tomaten',
        'Paprikapulver',
        'Olivenöl',
        'Mineralwasser',
        'Spülmittel',
      ],
    );
  });

  test('only Bananen and Milch are checked', () {
    expect(
      [
        for (final sample in germanSamples)
          if (sample.checked) sample.item.name,
      ],
      ['Bananen', 'Milch'],
    );
  });

  test('exactly the five Gulasch ingredients share the given recipe link', () {
    final linked = [
      for (final sample in germanSamples)
        if (sample.item.recipeLink != null) sample.item.name,
    ];

    expect(linked, [
      'Paprika',
      'Zwiebeln',
      'Rindergulasch',
      'Gehackte Tomaten',
      'Paprikapulver',
    ]);
    expect(
      {for (final sample in germanSamples) sample.item.recipeLink}
        ..remove(null),
      {const RecipeLink(recipeId: 'recipe-1', recipeName: 'Gulasch')},
    );
  });

  test('the dish soap is a household good without quantity', () {
    final dishSoap = germanSamples.last.item;

    expect(dishSoap.category, MarketCategory.householdGoods);
    expect(dishSoap.quantity, isNull);
    expect(dishSoap.unit, isNull);
  });

  test('English samples name the items and the recipe in English', () async {
    final englishSamples = sampleShoppingItems(
      await AppLocale.en.build(),
      recipeId: 'recipe-1',
    );

    expect(englishSamples.first.item.name, 'Bell peppers');
    expect(englishSamples.first.item.recipeLink?.recipeName, 'Goulash');
  });
}
