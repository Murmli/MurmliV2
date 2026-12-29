import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';

const _otherNames = [
  'Anna',
  'Ben',
  'Clara',
  'David',
  'Emil',
  'Fritz',
  'Greta',
  '',
];

const maxSampleMemberCount = 9;

final sampleOtherMember = sampleMembers(2).last;

/// The own person and up to eight others, the first of whom owns the list
/// unless [isOwner].
List<ShoppingListMember> sampleMembers(int count, {bool isOwner = true}) => [
  ShoppingListMember(
    id: 'sample-member-own',
    name: 'Mira',
    isOwner: isOwner,
    isOwn: true,
    isOwnershipOffered: false,
    colorIndex: null,
  ),
  for (final (index, name) in _otherNames.take(count - 1).indexed)
    ShoppingListMember(
      id: 'sample-member-$index',
      name: name,
      isOwner: !isOwner && index == 0,
      isOwn: false,
      isOwnershipOffered: false,
      colorIndex: index,
    ),
];
