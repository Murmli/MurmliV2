import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/flavor/app_endpoints_provider.dart';
import '../../../../core/identifiers/new_uuid.dart';
import '../../models/sharing/invitation_link.dart';
import '../../models/sharing/received_invitation.dart';

part 'pending_invitation_provider.g.dart';

/// The invitation a person has received and not yet answered, kept only in
/// memory. It outlives the sign-in and the name step.
@Riverpod(keepAlive: true)
class PendingInvitation extends _$PendingInvitation {
  @override
  ReceivedInvitation? build() {
    ref.listen(signedInAccountProvider, (previous, account) {
      if (previous != null && account == null) {
        clear();
      }
    });
    return null;
  }

  /// Whether [text] is an invitation link of this environment.
  bool isInvitationLink(String text) => _secretOf(text) != null;

  /// Returns whether [text] is an invitation link of this environment.
  bool receive(String text) {
    final secret = _secretOf(text);
    if (secret == null) {
      return false;
    }
    if (state?.secret != secret) {
      state = ReceivedInvitation(secret: secret, operationId: newUuid());
    }
    return true;
  }

  /// The server answers a repeated id with the stored rejection, so the next
  /// attempt needs a new one.
  void replaceOperationId(String rejectedOperationId) {
    if (state case ReceivedInvitation(:final secret, :final operationId)
        when operationId == rejectedOperationId) {
      state = ReceivedInvitation(secret: secret, operationId: newUuid());
    }
  }

  void clear() {
    if (state != null) {
      state = null;
    }
  }

  String? _secretOf(String text) => invitationSecretOf(
    text,
    invitationLinks: ref.read(appEndpointsProvider).invitationLinks,
  );
}
