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

/// The own person as the owner and up to eight others.
List<ShoppingListMember> sampleMembers(int count) => [
  const ShoppingListMember(
    id: 'sample-member-own',
    name: 'Mira',
    isOwner: true,
    isOwn: true,
    colorIndex: null,
  ),
  for (final (index, name) in _otherNames.take(count - 1).indexed)
    ShoppingListMember(
      id: 'sample-member-$index',
      name: name,
      isOwner: false,
      isOwn: false,
      colorIndex: index,
    ),
];
