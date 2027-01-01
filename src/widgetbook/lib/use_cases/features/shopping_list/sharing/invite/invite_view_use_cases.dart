import 'package:app/app/features/shopping_list/models/sharing/invite/invite_failure.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_state.dart';
import 'package:app/app/features/shopping_list/views/sharing/invite/invite_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_invitations.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_qr_code.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _invite(InviteState state, {SharingRestriction? restriction}) =>
    SheetPreview(
      builder: (_, _) => InviteView(
        state: state,
        restriction: restriction,
        qrCode: sampleQrCode,
        fullValidity: const Duration(hours: 1),
        now: sampleNow,
        onSendLink: (_) {},
        onCreate: () {},
        onRetry: () {},
        onRevoke: (_) {},
        onExpired: (_) {},
      ),
    );

@widgetbook.UseCase(
  name: 'Preparing',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget preparingInviteView(BuildContext context) =>
    _invite(const InvitePreparing());

@widgetbook.UseCase(
  name: 'Default',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget defaultInviteView(BuildContext context) => _invite(
  InviteOpened(
    shownInvitationId: sampleShownInvitationId,
    openInvitations: sampleInvitations,
  ),
);

@widgetbook.UseCase(
  name: 'Remaining time failed',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget loadFailedInviteView(BuildContext context) => _invite(
  const InviteOpened(
    shownInvitationId: sampleShownInvitationId,
    failure: InviteFailure(InviteStep.load, InviteFailureReason.unanswered),
  ),
);

@widgetbook.UseCase(
  name: 'Shown invitation revoked',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget revokedInviteView(BuildContext context) =>
    _invite(InviteOpened(openInvitations: [sampleInvitations.first]));

@widgetbook.UseCase(
  name: 'Too many open invitations',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget limitReachedInviteView(BuildContext context) => _invite(
  InviteOpened(
    openInvitations: sampleInvitations,
    failure: const InviteFailure(
      InviteStep.create,
      InviteFailureReason.limitReached,
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Rate limited',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget rateLimitedInviteView(BuildContext context) => _invite(
  const InviteFailed(
    InviteFailure(
      InviteStep.create,
      InviteFailureReason.rateLimited,
      retryAfter: Duration(minutes: 42),
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Not synced',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget notSyncedInviteView(BuildContext context) => _invite(
  const InviteFailed(
    InviteFailure(InviteStep.sync, InviteFailureReason.unanswered),
  ),
);

@widgetbook.UseCase(
  name: 'Server refuses to share',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget refusedInviteView(BuildContext context) => _invite(
  const InviteFailed(
    InviteFailure(InviteStep.create, InviteFailureReason.mayNotShare),
  ),
);

@widgetbook.UseCase(
  name: 'Account may not share',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget mayNotShareInviteView(BuildContext context) {
  final texts = context.t.accountRestriction;
  return _invite(
    const InviteOpened(),
    restriction: (
      message: texts.messages.general,
      actionLabel: texts.toSubscription,
      onAction: () {},
    ),
  );
}

@widgetbook.UseCase(
  name: 'Account may not share, with open invitations',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget mayNotShareWithOpenInvitationsInviteView(BuildContext context) {
  final texts = context.t.accountRestriction;
  return _invite(
    InviteOpened(openInvitations: [sampleInvitations.first]),
    restriction: (
      message: texts.messages.general,
      actionLabel: texts.toSubscription,
      onAction: () {},
    ),
  );
}

@widgetbook.UseCase(
  name: 'No longer the owner',
  type: InviteView,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget notOwnerInviteView(BuildContext context) => _invite(
  const InviteFailed(
    InviteFailure(InviteStep.create, InviteFailureReason.notOwner),
  ),
);
