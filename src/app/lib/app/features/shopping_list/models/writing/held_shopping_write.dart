import 'package:dart_mappable/dart_mappable.dart';

import '../items/shopping_item.dart';

part 'held_shopping_write.mapper.dart';

/// The commands a held write of items queued and the items as they were
/// before it, so the write can be withdrawn while the server has not seen it.
@MappableClass()
class HeldShoppingWrite with HeldShoppingWriteMappable {
  const HeldShoppingWrite({
    this.commandIds = const [],
    this.itemsBefore = const [],
  });

  final List<String> commandIds;
  final List<ShoppingItem> itemsBefore;

  /// Both writes, to be withdrawn together.
  HeldShoppingWrite join(HeldShoppingWrite other) => HeldShoppingWrite(
    commandIds: [...commandIds, ...other.commandIds],
    itemsBefore: [...itemsBefore, ...other.itemsBefore],
  );

  /// One write per item, each to be withdrawn on its own.
  List<HeldShoppingWrite> splitByItem() => [
    for (final (index, item) in itemsBefore.indexed)
      HeldShoppingWrite(commandIds: [commandIds[index]], itemsBefore: [item]),
  ];
}
