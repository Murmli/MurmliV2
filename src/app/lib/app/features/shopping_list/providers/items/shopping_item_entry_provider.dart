import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/identifiers/new_uuid.dart';
import '../../../../core/localization/effective_language_code_provider.dart';
import '../../../../core/logging/talker_provider.dart';
import '../../models/categories/market_category.dart';
import '../../models/items/new_shopping_item.dart';
import '../../models/items/pending_shopping_entry.dart';
import '../../models/writing/shopping_limits.dart';
import '../../models/writing/shopping_list_limit.dart';
import '../../models/writing/shopping_write_result.dart';
import '../screen/collapsed_shopping_categories_provider.dart';
import '../shopping_write_guard.dart';
import 'shopping_item_parser_provider.dart';
import 'shopping_item_repository_provider.dart';

part 'shopping_item_entry_provider.g.dart';

@Riverpod(keepAlive: true)
class ShoppingItemEntry extends _$ShoppingItemEntry {
  Future<void> _operations = Future.value();
  var _accountEpoch = 0;

  @override
  List<PendingShoppingEntry> build() {
    ref.watch(signedInAccountProvider.select((account) => account?.id));
    _accountEpoch++;
    return const [];
  }

  /// Returns null when the text is empty and nothing was submitted.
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
    final language = ref.read(effectiveLanguageCodeProvider);
    final accountEpoch = _accountEpoch;
    final entry = PendingShoppingEntry(
      id: newUuid(),
      listId: listId,
      text: trimmedText,
    );
    state = [...state, entry];
    return _enqueue(() => _process(entry, language, accountEpoch));
  }

  /// Completes once nothing entered into the list waits to be written.
  Future<void> whenWritten(String listId) async {
    while (ref.mounted && state.any((entry) => entry.listId == listId)) {
      await _operations;
    }
  }

  Future<ShoppingWriteResult> _process(
    PendingShoppingEntry entry,
    String language,
    int accountEpoch,
  ) async {
    try {
      if (accountEpoch != _accountEpoch) {
        return const ShoppingWriteResult.notReady();
      }
      final items = await _parse(entry.text, language);
      if (accountEpoch != _accountEpoch) {
        return const ShoppingWriteResult.notReady();
      }
      final result = await guardShoppingWrite(
        () => ref
            .read(shoppingItemRepositoryProvider)
            .addItems(entry.listId, items, language: language),
      );
      if (result is ShoppingWritten && ref.mounted) {
        await ref.read(collapsedShoppingCategoriesProvider.notifier).expand([
          for (final item in items) item.category,
        ]);
      }
      return result;
    } finally {
      if (ref.mounted) {
        state = [
          for (final pending in state)
            if (pending.id != entry.id) pending,
        ];
      }
    }
  }

  Future<List<NewShoppingItem>> _parse(String text, String language) async {
    try {
      final items = await ref
          .read(shoppingItemParserProvider)
          .parse(text, language: language);
      if (items.isNotEmpty) {
        return items;
      }
    } catch (exception, stackTrace) {
      // Errors too: every parser failure falls back to a miscellaneous item
      ref
          .read(talkerProvider)
          .error(
            'Parsing a shopping item failed with ${exception.runtimeType}',
            null,
            stackTrace,
          );
    }
    return [
      NewShoppingItem(name: text, category: MarketCategory.miscellaneous),
    ];
  }

  Future<ShoppingWriteResult> _enqueue(
    Future<ShoppingWriteResult> Function() step,
  ) {
    final result = _operations.then((_) => step());
    _operations = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
