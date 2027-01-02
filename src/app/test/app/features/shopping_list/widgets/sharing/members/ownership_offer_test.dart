import 'package:app/app/core/account_status/synced_account_status_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/membership_change_view.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_entry.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/members/members_sheet.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import '../../../../../../helpers/account_statuses.dart';
import '../../../../../../helpers/page_stack.dart';
import '../../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../../helpers/shopping_list/shared_list_tab.dart';
import '../../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock, otherMember;

const _listId = 'list';
const _offerPath = '/v1/scopes/$_listId/ownership-offer';

void main() {
  final translations = AppLocale.de.buildSync().shoppingList;
  final texts = translations.sharing.members;
  final restriction = AppLocale.de.buildSync().accountRestriction;
  final hint = find.byType(ConfirmationDialog);
  final sheet = find.byType(MembersSheet);
  final dialog = find.byType(MembershipChangeView);
  final badge = find.text(texts.offeredToYou);
  final offerToBen = find.byTooltip(texts.offer(name: 'Ben'));
  final offerToClara = find.byTooltip(texts.offer(name: 'Clara'));
  final withdrawFromBen = find.byTooltip(texts.withdrawOffer(name: 'Ben'));
  late FakeInvitationServer server;

  setUp(() => server = FakeInvitationServer());

  Map<String, Object?> ownList({bool isOfferedToBen = false}) => listBlock(
    _listId,
    'Wocheneinkauf',
    otherMembers: [
      otherMember('ben', 'Ben', ownershipOffered: isOfferedToBen),
      otherMember('clara', 'Clara'),
    ],
  );

  Map<String, Object?> listOfAnna() => listBlock(
    _listId,
    'Wocheneinkauf',
    ownRole: 'member',
    isOwnershipOffered: true,
    otherMembers: [
      otherMember('anna', 'Anna', role: 'owner'),
      otherMember('ben', 'Ben'),
    ],
  );

  Future<ProviderContainer> openTab(
    WidgetTester tester,
    Map<String, Object?> list, {
    List<Override> overrides = const [],
  }) => openSharedListTab(
    tester,
    server,
    scopes: [list],
    listId: _listId,
    overrides: overrides,
  );

  Future<void> tapAndConfirm(WidgetTester tester, Finder action) async {
    await tester.tap(action);
    await settleJoining(tester);
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
    );
    await settleJoining(tester);
    expect(dialog, findsNothing);
  }

  ListEntry entry(WidgetTester tester, String title) => tester.widget(
    find.ancestor(of: find.text(title), matching: find.byType(ListEntry)),
  );

  String? subtitleOf(WidgetTester tester, String name) => tester
      .widget<ListEntry>(
        find.descendant(
          of: find.ancestor(
            of: find.descendant(of: sheet, matching: find.text(name)),
            matching: find.byType(ShoppingListMemberEntry),
          ),
          matching: find.byType(ListEntry),
        ),
      )
      .subtitle;

  testWidgets('the owner offers the list to one member at a time and can '
      'withdraw the offer', (tester) async {
    await openTab(tester, ownList());
    await tapMemberCircles(tester);

    await tapAndConfirm(tester, offerToBen);

    expect(server.countOf(_offerPath, method: 'PUT'), 1);
    expect(subtitleOf(tester, 'Ben'), texts.offeredToMember);
    expect(subtitleOf(tester, 'Clara'), isNull);
    expect(offerToBen, findsNothing);
    expect(offerToClara, findsNothing);
    expect(badge, findsNothing);

    await tapAndConfirm(tester, withdrawFromBen);

    expect(server.countOf(_offerPath, method: 'DELETE'), 1);
    expect(subtitleOf(tester, 'Ben'), isNull);
    expect(offerToBen, findsOneWidget);
    expect(offerToClara, findsOneWidget);
  });

  testWidgets('the badge in the header opens the sheet, and accepting makes '
      'the recipient the owner and the owner a member', (tester) async {
    await openTab(tester, listOfAnna());

    await tester.tap(badge);
    await settleJoining(tester);

    expect(sheet, findsOneWidget);
    expect(find.text(texts.offerNotice.title(name: 'Anna')), findsOneWidget);
    await tapAndConfirm(tester, find.text(texts.acceptOffer));

    expect(server.countOf('$_offerPath/accept'), 1);
    expect(subtitleOf(tester, 'Me'), texts.ownOwner);
    expect(subtitleOf(tester, 'Anna'), isNull);
    expect(find.byTooltip(texts.remove(name: 'Anna')), findsOneWidget);
    expect(find.text(texts.acceptOffer), findsNothing);
    expect(find.text(texts.leave), findsNothing);
    expect(badge, findsNothing);
  });

  testWidgets('after declining the roles stay and the offer is gone', (
    tester,
  ) async {
    await openTab(tester, listOfAnna());
    await tapMemberCircles(tester);

    await tapAndConfirm(tester, find.text(texts.declineOffer));

    expect(server.countOf('$_offerPath/decline'), 1);
    expect(subtitleOf(tester, 'Anna'), texts.owner);
    expect(find.text(texts.acceptOffer), findsNothing);
    expect(find.text(texts.declineOffer), findsNothing);
    expect(badge, findsNothing);
  });

  testWidgets('without a network the recipient still sees the offer but '
      'cannot answer it', (tester) async {
    final container = await openTab(tester, listOfAnna());
    container.read(networkAvailableProvider.notifier).state = false;
    await settleJoining(tester);

    await tester.tap(badge);
    await settleJoining(tester);

    expect(find.text(texts.offerNotice.title(name: 'Anna')), findsOneWidget);
    expect(entry(tester, texts.acceptOffer).isEnabled, isFalse);
    expect(entry(tester, texts.declineOffer).isEnabled, isFalse);
  });

  testWidgets('without a network the owner cannot withdraw an offer', (
    tester,
  ) async {
    final container = await openTab(tester, ownList(isOfferedToBen: true));
    container.read(networkAvailableProvider.notifier).state = false;
    await settleJoining(tester);

    await tapMemberCircles(tester);

    final button = tester.widget<RoundIconButton>(
      find.ancestor(
        of: withdrawFromBen,
        matching: find.byType(RoundIconButton),
      ),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('a recipient who may not take over sees why instead of the '
      'question, and the offer stays open and can be declined', (tester) async {
    final container = await openTab(tester, listOfAnna());
    await storeAccountStatus(tester, container, onlyWritingStatus);
    await tapMemberCircles(tester);

    await tapText(tester, texts.acceptOffer);

    expect(dialog, findsNothing);
    expect(
      find.descendant(
        of: hint,
        matching: find.text(restriction.titles.takeOverOwnership),
      ),
      findsOneWidget,
    );
    await tapText(tester, restriction.close);
    expect(hint, findsNothing);
    expect(server.countOf('$_offerPath/accept'), 0);
    expect(find.text(texts.acceptOffer), findsOneWidget);

    await tapAndConfirm(tester, find.text(texts.declineOffer));
    expect(hint, findsNothing);
    expect(server.countOf('$_offerPath/decline'), 1);
  });

  testWidgets('after the server has refused to hand over the list, the hint '
      'above the sheet tells the new status and leads to the subscription', (
    tester,
  ) async {
    final container = await openTab(tester, listOfAnna());
    await storeAccountStatus(tester, container, creditsStatus);
    server.acceptOwnershipOffer = (_) async {
      server.accountStatus = (scopeId: 'personal', status: refundLockedStatus);
      return problem(403, 'account-may-not-take-over-ownership');
    };
    await tapMemberCircles(tester);

    await tapAndConfirm(tester, find.text(texts.acceptOffer));

    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
        of: hint,
        matching: find.text(restriction.messages.refundLocked),
      ),
      findsOneWidget,
    );
    expect(server.countOf('$_offerPath/accept'), 1);
    await tapText(tester, restriction.toSubscription);
    expect(hint, findsNothing);
    expect(sheet, findsNothing);
    expect(pageStackOf(container), [HomeRoute.name, CreditsRoute.name]);
  });

  testWidgets('a refusal that the status does not explain keeps its '
      'message', (tester) async {
    await openTab(tester, listOfAnna());
    server.acceptOwnershipOffer = (_) async =>
        problem(403, 'account-may-not-take-over-ownership');
    await tapMemberCircles(tester);

    await tester.tap(find.text(texts.acceptOffer));
    await settleJoining(tester);
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
    );
    await settleJoining(tester);

    expect(hint, findsNothing);
    expect(find.text(texts.ended.mayNotTakeOver.title), findsOneWidget);
  });

  testWidgets('a refusal ends the request although the new status never '
      'reaches the app', (tester) async {
    await openTab(
      tester,
      listOfAnna(),
      overrides: [
        syncedAccountStatusProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    server.acceptOwnershipOffer = (_) async {
      server.accountStatus = (scopeId: 'personal', status: refundLockedStatus);
      return problem(403, 'account-may-not-take-over-ownership');
    };
    await tapMemberCircles(tester);
    await tester.tap(find.text(texts.acceptOffer));
    await settleJoining(tester);
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
    );
    await settleJoining(tester);
    expect(find.text(texts.requesting), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await settleJoining(tester);

    expect(find.text(texts.requesting), findsNothing);
    expect(find.text(texts.ended.mayNotTakeOver.title), findsOneWidget);
  });
}
