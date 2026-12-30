import 'package:dart_mappable/dart_mappable.dart';

part 'shopping_list_member.mapper.dart';

/// An active or former member of a list.
@MappableClass()
class ShoppingListMember with ShoppingListMemberMappable {
  const ShoppingListMember({
    required this.id,
    required this.name,
    required this.isOwner,
    required this.isOwn,
    required this.isOwnershipOffered,
    required this.colorIndex,
  });

  /// Belongs to the membership: the same person has another id in every list.
  final String id;

  /// Empty for accounts from the time before display names.
  final String name;
  final bool isOwner;
  final bool isOwn;

  /// Whether the owner has offered this member the list; only the owner and
  /// this member learn it.
  final bool isOwnershipOffered;

  /// Position among the other people of the list, `null` for the own person,
  /// who has no color.
  final int? colorIndex;
}
