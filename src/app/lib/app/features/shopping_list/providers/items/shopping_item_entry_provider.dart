import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/localization/effective_language_code_provider.dart';
import '../../data/items/shopping_item_repository.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../models/writing/shopping_write_result.dart';
import '../screen/collapsed_shopping_categories_provider.dart';
import '../shopping_write_guard.dart';
import 'shopping_item_repository_provider.dart';

part 'shopping_item_entry_provider.g.dart';

class ShoppingItemEntry {
  const ShoppingItemEntry(
    this._repository,
    this._language,
    this._collapsedCategories,
  );

  final ShoppingItemRepository _repository;
  final String _language;
  final CollapsedShoppingCategories _collapsedCategories;

  /// Adds the text as one item the server still has to refine. Returns null
  /// when the text is empty and nothing was submitted.
  Future<ShoppingWriteResult?> submit({
    required String listId,
    required String text,
  }) async {
    final trimmedText = trimName(text);
    if (trimmedText.isEmpty) {
      return null;
    }
    if (!isValidItemName(trimmedText)) {
      return const ShoppingWriteResult.limitExceeded(
        ShoppingListLimit.itemNameTooLong,
      );
    }
    final item = NewShoppingItem(
      name: trimmedText,
      category: MarketCategory.miscellaneous,
      isFreeText: true,
    );
    final result = await guardShoppingWrite(
      () => _repository.addItems(listId, [item], language: _language),
    );
    if (result is ShoppingWritten) {
      await _collapsedCategories.expand([item.category]);
    }
    return result;
  }
}

@Riverpod(keepAlive: true)
ShoppingItemEntry shoppingItemEntry(Ref ref) => ShoppingItemEntry(
  ref.watch(shoppingItemRepositoryProvider),
  ref.watch(effectiveLanguageCodeProvider),
  ref.watch(collapsedShoppingCategoriesProvider.notifier),
);
