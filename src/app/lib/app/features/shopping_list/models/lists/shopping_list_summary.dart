import 'package:dart_mappable/dart_mappable.dart';

part 'shopping_list_summary.mapper.dart';

@MappableClass()
class ShoppingListSummary with ShoppingListSummaryMappable {
  const ShoppingListSummary({
    required this.id,
    required this.name,
    required this.openItemCount,
    required this.itemCount,
    required this.isOwned,
  });

  final String id;
  final String name;
  final int openItemCount;
  final int itemCount;

  /// Counts towards the limit of own lists per account.
  final bool isOwned;
}
