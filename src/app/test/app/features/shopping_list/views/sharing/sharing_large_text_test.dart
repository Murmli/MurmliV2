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

      testWidgets('the members and their roles are complete', (tester) async {
        await showSheet(
          tester,
          MembersView(
            members: const [
              ShoppingListMember(
                id: 'own',
                name: 'Me',
                isOwner: true,
                isOwn: true,
                isOwnershipOffered: false,
                colorIndex: null,
              ),
              ShoppingListMember(
                id: 'ben',
                name: 'Ben',
                isOwner: false,
                isOwn: false,
                isOwnershipOffered: false,
                colorIndex: 0,
              ),
            ],
            canChange: true,
            onInvite: () {},
            onRemoveMember: (_) {},
            onEndSharing: () {},
            onLeave: () {},
            onDeleteList: () {},
          ),
        );

        expectCompleteTexts(tester, [
          members.ownOwner,
          'Ben',
          members.endSharing,
        ]);
      });

      for (final failure in const [
        null,
        InviteFailure(InviteStep.create, InviteFailureReason.mayNotShare),
      ]) {
        testWidgets('the open invitations are complete with failure '
            '${failure?.reason.name}', (tester) async {
          await showSheet(
            tester,
            InviteView(
              state: InviteOpened(
                shownInvitationId: failure == null ? 'shown' : null,
                openInvitations: [
                  OpenInvitation(
                    invitationId: 'shown',
                    expiresAt: now.add(const Duration(hours: 1)),
                  ),
                ],
                failure: failure,
              ),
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
            if (failure == null) ...[
              invite.open.shown,
              invite.sendLink,
            ] else ...[
              invite.open.other,
              invite.errors.mayNotShare.hint,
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
