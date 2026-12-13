import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/storage/preference_keys.dart';
import '../../../../core/storage/shared_preferences_provider.dart';
import '../../models/categories/market_category.dart';

part 'collapsed_shopping_categories_provider.g.dart';

@Riverpod(keepAlive: true)
class CollapsedShoppingCategories extends _$CollapsedShoppingCategories {
  @override
  Set<MarketCategory> build() {
    final storedKeys =
        ref
            .watch(sharedPreferencesProvider)
            .getStringList(PreferenceKeys.shoppingListCollapsedCategories) ??
        const [];
    return {for (final key in storedKeys) ?MarketCategory.fromKey(key)};
  }

  Future<void> toggle(MarketCategory category) => _store(
    state.contains(category)
        ? state.difference({category})
        : {...state, category},
  );

  Future<void> expand(Iterable<MarketCategory> categories) async {
    if (!categories.any(state.contains)) {
      return;
    }
    await _store(state.difference(categories.toSet()));
  }

  Future<void> _store(Set<MarketCategory> collapsed) async {
    state = collapsed;
    await ref.read(sharedPreferencesProvider).setStringList(
      PreferenceKeys.shoppingListCollapsedCategories,
      [for (final category in collapsed) category.key],
    );
  }
}
