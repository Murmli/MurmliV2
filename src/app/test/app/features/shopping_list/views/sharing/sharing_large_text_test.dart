import 'dart:async';

import 'package:app/app/features/shopping_list/models/sharing/invite/invite_failure.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/invite_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/invite/open_invitation.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/membership_change_state.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/views/sharing/invite/invite_view.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/members_view.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/membership_change_view.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/qr_code/qr_code_matrix.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

void main() {
  final sharing = AppLocale.de.buildSync().shoppingList.sharing;
  final invite = sharing.invite;
  final restriction = AppLocale.de.buildSync().accountRestriction;
  final members = sharing.members;
  final now = DateTime.utc(2026);

  for (final textScale in const [2.0, 3.1]) {
    group('on a screen of 320 x 568 at text scale $textScale', () {
      Future<BuildContext> pumpHost(WidgetTester tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await pumpView(tester, const SizedBox());
        return tester.element(find.byType(Scaffold));
      }

      Future<void> showSheet(WidgetTester tester, Widget view) async {
        final host = await pumpHost(tester);
        unawaited(showAppBottomSheet<void>(host, builder: (_, _) => view));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      Future<void> showChangeDialog(
        WidgetTester tester,
        MembershipChange change,
        MembershipChangeState state,
      ) async {
        final host = await pumpHost(tester);
        unawaited(
          showAsyncConfirmationDialog(
            host,
            builder: (_, close) => MembershipChangeView(
              change: change,
              state: state,
              onConfirm: () {},
              onClose: close,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      void expectCompleteTexts(WidgetTester tester, List<String> texts) {
        expect(tester.takeException(), isNull);
        for (final text in texts) {
          final paragraphs = tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.text(text),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraphs, isNotEmpty, reason: text);
          for (final paragraph in paragraphs) {
            expect(paragraph.didExceedMaxLines, isFalse, reason: text);
          }
        }
      }

      for (final (scenario, own, other, texts) in [
        (
          'their roles',
          _member('own', 'Me', isOwner: true),
          _member('ben', 'Ben'),
          [members.ownOwner, 'Ben', members.endSharing],
        ),
        (
          'an offer the owner made',
          _member('own', 'Me', isOwner: true),
          _member('ben', 'Ben', isOwnershipOffered: true),
          ['Ben', members.offeredToMember],
        ),
        (
          'an offer to the own person',
          _member('own', 'Me', isOwnershipOffered: true),
          _member('anna', 'Anna', isOwner: true),
          [
            members.offerNotice.title(name: 'Anna'),
            members.offerNotice.message(name: 'Anna'),
            members.acceptOffer,
            members.declineOffer,
            members.owner,
          ],
        ),
      ]) {
        testWidgets('the members are complete with $scenario', (tester) async {
          await showSheet(
            tester,
            MembersView(
              members: [own, other],
              canChange: true,
              onInvite: () {},
              onChange: (_) {},
              onDeleteList: () {},
            ),
          );

          expectCompleteTexts(tester, texts);
        });
      }

      testWidgets('the buttons of a member are below the name, which keeps the '
          'full width', (tester) async {
        await showSheet(
          tester,
          MembersView(
            members: [
              _member('own', 'Me', isOwner: true),
              _member('ben', 'Ben'),
            ],
            canChange: true,
            onInvite: () {},
            onChange: (_) {},
            onDeleteList: () {},
          ),
        );

        expect(
          tester.getTopLeft(find.byTooltip(members.offer(name: 'Ben'))).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(find.text('Ben')).dy),
        );
      });

      for (final (scenario, failure, isRestricted) in const [
        ('a shown one', null, false),
        (
          'a refusal',
          InviteFailure(InviteStep.create, InviteFailureReason.mayNotShare),
          false,
        ),
        ('the way to a purchase', null, true),
      ]) {
        testWidgets('the open invitations are complete with $scenario', (
          tester,
        ) async {
          final isShown = failure == null && !isRestricted;
          await showSheet(
            tester,
            InviteView(
              state: InviteOpened(
                shownInvitationId: isShown ? 'shown' : null,
                openInvitations: [
                  OpenInvitation(
                    invitationId: 'shown',
                    expiresAt: now.add(const Duration(hours: 1)),
                  ),
                ],
                failure: failure,
              ),
              restriction: isRestricted
                  ? (
                      message: restriction.messages.purchaseConfirming,
                      actionLabel: restriction.toPurchase,
                      onAction: () {},
                    )
                  : null,
              qrCode: QrCodeMatrix(moduleCount: 21, isDark: (_, _) => true),
              fullValidity: const Duration(hours: 1),
              now: now,
              onSendLink: (_) {},
              onCreate: () {},
              onRetry: () {},
              onRevoke: (_) {},
              onExpired: (_) {},
            ),
          );

          expectCompleteTexts(tester, [
            invite.validFor(duration: invite.duration.minutes(n: 60)),
            if (isShown) ...[
              invite.open.shown,
              invite.sendLink,
            ] else ...[
              invite.open.other,
              invite.errors.mayNotShare.title,
            ],
            if (failure != null) invite.errors.mayNotShare.hint,
            if (isRestricted) ...[
              restriction.messages.purchaseConfirming,
              restriction.toPurchase,
            ],
          ]);
        });
      }

      for (final (state, texts) in [
        (
          const MembershipChangeAsking(
            failure: MembershipChangeFailureReason.unanswered,
          ),
          [members.errors.unanswered.leaveHint, members.leaveDialog.confirm],
        ),
        (const MembershipChangeRequesting(), [members.requesting]),
        (
          const MembershipChangeEnded(MembershipChangeEnd.leftBeforeSync),
          [members.ended.leftBeforeSync.message, members.close],
        ),
      ]) {
        testWidgets('the dialog is complete: $state', (tester) async {
          await showChangeDialog(tester, const LeaveList(), state);

          expectCompleteTexts(tester, texts);
          final lastButton = find.byType(
            state is MembershipChangeEnded ? FilledButton : TextButton,
          );
          await tester.ensureVisible(lastButton);
          await tester.pump(const Duration(seconds: 1));
          expect(lastButton.hitTestable(), findsOneWidget);
        });
      }
    });
  }
}

ShoppingListMember _member(
  String id,
  String name, {
  bool isOwner = false,
  bool isOwnershipOffered = false,
}) => ShoppingListMember(
  id: id,
  name: name,
  isOwner: isOwner,
  isOwn: id == 'own',
  isOwnershipOffered: isOwnershipOffered,
  colorIndex: id == 'own' ? null : 0,
);
