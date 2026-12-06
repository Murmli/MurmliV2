import 'package:dart_mappable/dart_mappable.dart';

part 'pending_shopping_entry.mapper.dart';

@MappableClass()
class PendingShoppingEntry with PendingShoppingEntryMappable {
  const PendingShoppingEntry({
    required this.id,
    required this.listId,
    required this.text,
  });

  final String id;
  final String listId;
  final String text;
}
