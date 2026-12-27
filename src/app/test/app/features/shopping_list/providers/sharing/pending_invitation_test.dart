import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/preferences.dart';
import '../../../../../helpers/provider_container.dart';
import '../../../../../helpers/shopping_list/invitations.dart';

void main() {
  late ProviderContainer container;

  setUp(() async => container = createContainer(await createPreferences()));

  PendingInvitation invitations() =>
      container.read(pendingInvitationProvider.notifier);

  test('a text that is no invitation link leaves the pending one alone', () {
    expect(invitations().receive(invitationLink), isTrue);

    expect(invitations().receive('https://dev.murmli.de/family'), isFalse);

    expect(container.read(pendingInvitationProvider)?.secret, invitationSecret);
  });

  test('receiving the pending invitation again keeps its operation id, '
      'another one replaces both', () {
    invitations().receive(invitationLink);
    final first = container.read(pendingInvitationProvider)!;

    invitations().receive(invitationLink);
    expect(container.read(pendingInvitationProvider), same(first));

    invitations().receive(otherInvitationLink);
    final second = container.read(pendingInvitationProvider)!;
    expect(second.secret, otherInvitationSecret);
    expect(second.operationId, isNot(first.operationId));
  });

  test('a late rejection of a replaced invitation keeps the operation id of '
      'the new one', () {
    invitations().receive(invitationLink);
    final replaced = container.read(pendingInvitationProvider)!;
    invitations().receive(otherInvitationLink);
    final pending = container.read(pendingInvitationProvider);

    invitations().replaceOperationId(replaced.operationId);

    expect(container.read(pendingInvitationProvider), same(pending));
  });

  test('the invitation outlives a sign-in', () async {
    invitations().receive(invitationLink);

    await signIn(container);

    expect(container.read(pendingInvitationProvider)?.secret, invitationSecret);
  });

  test('signing out, deleting the account and a session ended by the server '
      'clear the invitation', () async {
    final endings = {
      'sign-out': (SignedInAccount account) => account.signOut(),
      'deletion': (SignedInAccount account) => account.deleteAccount(),
      'ended session': (SignedInAccount account) =>
          account.accessToken(rejected: issuedJsonWebToken),
    };
    for (final MapEntry(key: name, value: end) in endings.entries) {
      await signIn(container);
      final account = container.read(signedInAccountProvider.notifier);
      await account.accessToken();
      invitations().receive(invitationLink);
      if (name == 'ended session') {
        recordAuthenticationRequests(
          container,
          respondFromAuth: (_) async => jsonResponse({}, statusCode: 401),
        );
      }

      await end(account);

      expect(container.read(signedInAccountProvider), isNull, reason: name);
      expect(container.read(pendingInvitationProvider), isNull, reason: name);
    }
  });

  test('the text of the invitation and of a state around it hides the secret '
      'and the operation id', () {
    invitations().receive(invitationLink);
    final invitation = container.read(pendingInvitationProvider)!;

    final text = '$invitation ${AsyncData(invitation)}';

    expect(text, isNot(contains(invitationSecret)));
    expect(text, isNot(contains(invitation.operationId)));
  });
}
