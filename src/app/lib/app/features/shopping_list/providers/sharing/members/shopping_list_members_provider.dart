import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../models/sharing/members/shopping_list_member.dart';
import '../../lists/shopping_list_repository_provider.dart';

part 'shopping_list_members_provider.g.dart';

@riverpod
Stream<List<ShoppingListMember>> shoppingListMembers(Ref ref, String listId) =>
    ref.watch(shoppingListRepositoryProvider).watchMembers(listId);
