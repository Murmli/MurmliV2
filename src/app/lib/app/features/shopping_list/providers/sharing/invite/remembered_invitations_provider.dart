import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../../core/authentication/signed_in_account_provider.dart';
import '../../../models/lists/shopping_list_summary.dart';
import '../../../models/sharing/invite/remembered_invitation.dart';
import '../../lists/ready_shopping_lists_provider.dart';

part 'remembered_invitations_provider.g.dart';

/// The last invitation created on this device per list id, kept only in
/// memory, because the server cannot tell its link again.
@Riverpod(keepAlive: true)
class RememberedInvitations extends _$RememberedInvitations {
  @override
  Map<String, RememberedInvitation> build() {
    ref.listen(signedInAccountProvider, (previous, account) {
      if (previous != null && account == null) {
        state = const {};
      }
    });
    // Another device can hand over the list, which ends its invitations.
    ref.listen(readyShoppingListsProvider, (_, lists) {
      for (final list in lists ?? const <ShoppingListSummary>[]) {
        if (!list.isOwned && state.containsKey(list.id)) {
          forget(list.id);
        }
      }
    });
    return const {};
  }

  void remember(String listId, RememberedInvitation invitation) =>
      state = {...state, listId: invitation};

  /// The time that remains when the server lists the invitation for the first
  /// time is its full validity.
  void setValidity(String listId, Duration remaining) {
    final invitation = state[listId];
    if (invitation != null && invitation.fullValidity == null) {
      remember(
        listId,
        RememberedInvitation(
          invitationId: invitation.invitationId,
          link: invitation.link,
          fullValidity: remaining,
        ),
      );
    }
  }

  /// Must run when the invitations of a list end on the server, such as by
  /// removing a member or by ending the sharing.
  void forget(String listId) => state = {...state}..remove(listId);
}
