import 'package:dart_mappable/dart_mappable.dart';

import 'invite_failure.dart';
import 'open_invitation.dart';

part 'invite_state.mapper.dart';

/// Holds no link, because the generated text of the state would contain it.
@MappableClass()
sealed class InviteState with InviteStateMappable {
  const InviteState();

  InviteOpened get asOpened => switch (this) {
    final InviteOpened opened => opened,
    _ => const InviteOpened(),
  };

  /// Ends the step that failed. Others may still be waiting for their turn.
  InviteState failedWith(InviteFailure failure) => switch (this) {
    final InviteOpened opened
        when failure.reason != InviteFailureReason.notOwner =>
      opened.copyWith(
        isCreating: failure.step != InviteStep.create && opened.isCreating,
        revokingInvitationId: failure.step == InviteStep.revoke
            ? null
            : opened.revokingInvitationId,
        failure: failure,
      ),
    _ => InviteFailed(failure),
  };

  /// Leaves only what does not need the right to share.
  InviteState withoutSharing() => switch (this) {
    InviteOpened(:final failure) && final opened => opened.copyWith(
      shownInvitationId: null,
      isCreating: false,
      failure: switch (failure?.step) {
        InviteStep.create || InviteStep.share => null,
        _ => failure,
      },
    ),
    InviteFailed(failure: InviteFailure(step: InviteStep.create, :final reason))
        when reason != InviteFailureReason.notOwner =>
      const InviteOpened(),
    _ => this,
  };

  /// Lists the open invitations next to the failure, if there are any.
  InviteState withOpenInvitations(List<OpenInvitation> openInvitations) =>
      switch (this) {
        final InviteOpened opened => opened.copyWith(
          openInvitations: openInvitations,
        ),
        InviteFailed(:final failure) when openInvitations.isNotEmpty =>
          InviteOpened(openInvitations: openInvitations, failure: failure),
        _ => this,
      };
}

@MappableClass()
final class InvitePreparing extends InviteState with InvitePreparingMappable {
  const InvitePreparing();
}

/// There is nothing to show but the failure.
@MappableClass()
final class InviteFailed extends InviteState with InviteFailedMappable {
  const InviteFailed(this.failure);

  final InviteFailure failure;
}

@MappableClass()
final class InviteOpened extends InviteState with InviteOpenedMappable {
  const InviteOpened({
    this.shownInvitationId,
    this.openInvitations = const [],
    this.isCreating = false,
    this.revokingInvitationId,
    this.failure,
  });

  final String? shownInvitationId;

  /// Lacks the shown invitation until the server has listed it.
  final List<OpenInvitation> openInvitations;
  final bool isCreating;
  final String? revokingInvitationId;
  final InviteFailure? failure;

  OpenInvitation? get shownInvitation => openInvitations
      .where((invitation) => invitation.invitationId == shownInvitationId)
      .firstOrNull;

  InviteOpened without(String invitationId) => copyWith(
    shownInvitationId: shownInvitationId == invitationId
        ? null
        : shownInvitationId,
    openInvitations: [
      for (final invitation in openInvitations)
        if (invitation.invitationId != invitationId) invitation,
    ],
  );
}
