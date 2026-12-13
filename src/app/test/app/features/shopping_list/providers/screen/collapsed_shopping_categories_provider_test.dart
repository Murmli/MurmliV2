import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/providers/screen/collapsed_shopping_categories_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/preferences.dart';
import '../../../../../helpers/provider_container.dart';

void main() {
  group('CollapsedShoppingCategories', () {
    test('build without stored value collapses no category', () async {
      final container = createContainer(await createPreferences());

      expect(container.read(collapsedShoppingCategoriesProvider), isEmpty);
    });

    test('build ignores stored keys this version does not know', () async {
      final container = createContainer(
        await createPreferences({
          PreferenceKeys.shoppingListCollapsedCategories: [
            'beverages',
            'unknownCategory',
          ],
        }),
      );

      expect(container.read(collapsedShoppingCategoriesProvider), {
        MarketCategory.beverages,
      });
    });

    test('toggle persists the collapsed category so a new container restores '
        'it, a second toggle expands it again', () async {
      final container = createContainer(await createPreferences());

      await container
          .read(collapsedShoppingCategoriesProvider.notifier)
          .toggle(MarketCategory.beverages);

      expect(container.read(collapsedShoppingCategoriesProvider), {
        MarketCategory.beverages,
      });
      final restartedContainer = createContainer(await reopenPreferences());
      expect(restartedContainer.read(collapsedShoppingCategoriesProvider), {
        MarketCategory.beverages,
      });

      await restartedContainer
          .read(collapsedShoppingCategoriesProvider.notifier)
          .toggle(MarketCategory.beverages);

      expect(
        restartedContainer.read(collapsedShoppingCategoriesProvider),
        isEmpty,
      );
    });

    test('expand reopens only the given collapsed categories and persists '
        'the rest', () async {
      final container = createContainer(
        await createPreferences({
          PreferenceKeys.shoppingListCollapsedCategories: [
            'beverages',
            'dairy',
          ],
        }),
      );

      await container.read(collapsedShoppingCategoriesProvider.notifier).expand(
        [MarketCategory.dairy, MarketCategory.fruits],
      );

      expect(container.read(collapsedShoppingCategoriesProvider), {
        MarketCategory.beverages,
      });
      final restartedContainer = createContainer(await reopenPreferences());
      expect(restartedContainer.read(collapsedShoppingCategoriesProvider), {
        MarketCategory.beverages,
      });
    });
  });
}
