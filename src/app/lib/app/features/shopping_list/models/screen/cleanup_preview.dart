import 'package:dart_mappable/dart_mappable.dart';

import '../items/shopping_item.dart';
import 'cleanup_scope.dart';
import 'shopping_list_screen_state.dart';

part 'cleanup_preview.mapper.dart';

const _maxNamedItems = 3;

@MappableClass()
class CleanupPreview with CleanupPreviewMappable {
  const CleanupPreview({
    required this.listId,
    required this.scope,
    required this.itemIds,
    required this.names,
  });

  final String listId;
  final CleanupScope scope;
  final List<String> itemIds;

  /// In display order, empty when more than three items would be removed.
  final List<String> names;

  int get count => itemIds.length;
}

/// In display order: items still held in their category come first.
List<ShoppingItem> cleanupItemsOf(
  ShoppingListScreenOpened state,
  CleanupScope scope,
) => [
  for (final group in state.groups)
    for (final item in group.items)
      if (scope == CleanupScope.all || item.checked) item,
  ...state.checkedItems,
];

CleanupPreview? buildCleanupPreview(
  ShoppingListScreenOpened state,
  CleanupScope scope,
) {
  final items = cleanupItemsOf(state, scope);
  if (items.isEmpty) {
    return null;
  }
  return CleanupPreview(
    listId: state.listId,
    scope: scope,
    itemIds: [for (final item in items) item.id],
    names: items.length <= _maxNamedItems
        ? [for (final item in items) item.name]
        : const [],
  );
}
