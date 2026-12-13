import 'package:dart_mappable/dart_mappable.dart';

import '../writing/held_shopping_write.dart';
import 'shopping_item.dart';

part 'deletion_undo.mapper.dart';

/// Deleted items that the user can still restore together, as the list showed
/// them, and their held deletion.
@MappableClass()
class DeletionUndo with DeletionUndoMappable {
  const DeletionUndo({
    this.items = const [],
    this.heldDeletion = const HeldShoppingWrite(),
  });

  final List<ShoppingItem> items;
  final HeldShoppingWrite heldDeletion;
}
