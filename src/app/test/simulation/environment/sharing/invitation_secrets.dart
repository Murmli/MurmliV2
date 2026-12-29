/// The secrets of the invitations of one run. Everything else names an
/// invitation by its id, so that no output can contain a secret.
class InvitationSecrets {
  final _invitations = <String, ({String scopeId, String secret})>{};

  void keep({
    required String invitationId,
    required String scopeId,
    required String secret,
  }) => _invitations[invitationId] = (scopeId: scopeId, secret: secret);

  String secretOf(String invitationId) =>
      _invitations[invitationId]?.secret ??
      (throw StateError('No device created the invitation $invitationId'));

  ({String invitationId, String scopeId}) invitationWith(String secret) {
    for (final MapEntry(key: invitationId, value: invitation)
        in _invitations.entries) {
      if (invitation.secret == secret) {
        return (invitationId: invitationId, scopeId: invitation.scopeId);
      }
    }
    throw StateError('No device created the invitation of this secret');
  }
}
