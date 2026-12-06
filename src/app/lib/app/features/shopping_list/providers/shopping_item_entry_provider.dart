import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/identifiers/new_uuid.dart';
import '../../../core/localization/effective_language_code_provider.dart';
import '../../../core/logging/talker_provider.dart';
import '../models/market_category.dart';
import '../models/new_shopping_item.dart';
import '../models/pending_shopping_entry.dart';
import '../models/shopping_limits.dart';
import '../models/shopping_list_limit.dart';
import '../models/shopping_write_result.dart';
import 'shopping_item_parser_provider.dart';
import 'shopping_item_repository_provider.dart';
import 'shopping_write_guard.dart';

part 'shopping_item_entry_provider.g.dart';

@Riverpod(keepAlive: true)
class ShoppingItemEntry extends _$ShoppingItemEntry {
  Future<void> _operations = Future.value();

  @override
  List<PendingShoppingEntry> build() => const [];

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
    final entry = PendingShoppingEntry(
      id: newUuid(),
      listId: listId,
      text: trimmedText,
    );
    state = [...state, entry];
    return _enqueue(() => _process(entry, language));
  }

  Future<ShoppingWriteResult> _process(
    PendingShoppingEntry entry,
    String language,
  ) async {
    try {
      final items = await _parse(entry.text, language);
      return await guardShoppingWrite(
        () => ref
            .read(shoppingItemRepositoryProvider)
            .addItems(entry.listId, items, language: language),
      );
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
    } on Exception catch (exception, stackTrace) {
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
