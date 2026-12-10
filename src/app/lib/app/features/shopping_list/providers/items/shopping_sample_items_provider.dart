import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/identifiers/new_uuid.dart';
import '../../../../core/localization/effective_language_code_provider.dart';
import '../../data/items/shopping_item_repository.dart';
import '../../data/shopping_list_exceptions.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/samples/filler_shopping_items.dart';
import '../../models/samples/sample_shopping_items.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../models/writing/shopping_write_result.dart';
import '../screen/shopping_debug_tools_provider.dart';
import '../shopping_write_guard.dart';
import 'shopping_item_repository_provider.dart';

part 'shopping_sample_items_provider.g.dart';

class ShoppingSampleItems {
  const ShoppingSampleItems(this._repository, this._language);

  final ShoppingItemRepository _repository;
  final String _language;

  Future<ShoppingWriteResult> addSamples(
    String listId,
    Translations translations,
  ) => guardShoppingWrite(
    () =>
        _write(listId, sampleShoppingItems(translations, recipeId: newUuid())),
  );

  Future<ShoppingWriteResult> fill(String listId, Translations translations) =>
      guardShoppingWrite(() async {
        final existingCount =
            (await _repository.watchItems(listId).first).length;
        final room = maxItemsPerList - existingCount;
        if (room <= 0) {
          throw const ShoppingListLimitExceededException(
            ShoppingListLimit.itemsPerList,
          );
        }
        await _write(
          listId,
          fillerShoppingItems(
            translations,
            startNumber: existingCount + 1,
            count: room,
          ),
        );
      });

  Future<void> _write(
    String listId,
    List<({NewShoppingItem item, bool checked})> drafts,
  ) async {
    final itemIds = await _repository.addItems(listId, [
      for (final draft in drafts) draft.item,
    ], language: _language);
    for (final (index, draft) in drafts.indexed) {
      if (draft.checked) {
        await _repository.setChecked(itemIds[index], checked: true);
      }
    }
  }
}

@Riverpod(keepAlive: true)
ShoppingSampleItems shoppingSampleItems(Ref ref) {
  if (!ref.watch(shoppingDebugToolsProvider)) {
    throw StateError(
      'Sample and filler items exist only in debug builds and the local flavor.',
    );
  }
  return ShoppingSampleItems(
    ref.watch(shoppingItemRepositoryProvider),
    ref.watch(effectiveLanguageCodeProvider),
  );
}
