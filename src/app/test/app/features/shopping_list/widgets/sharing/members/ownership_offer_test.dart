import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/membership_change_view.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_entry.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/members/members_sheet.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock, otherMember;

const _listId = 'list';
const _offerPath = '/v1/scopes/$_listId/ownership-offer';

void main() {
  final translations = AppLocale.de.buildSync().shoppingList;
  final texts = translations.sharing.members;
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

  Map<String, Object?> listOfAnna({required bool isOffered}) => listBlock(
    _listId,
    'Wocheneinkauf',
    ownRole: 'member',
    isOwnershipOffered: isOffered,
    otherMembers: [
      otherMember('anna', 'Anna', role: 'owner'),
      otherMember('ben', 'Ben'),
    ],
  );

  Future<ProviderContainer> openTab(
    WidgetTester tester,
    Map<String, Object?> list,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clock = Clock(tester.binding.clock.now);
    server
      ..clock = clock
      ..scopes = [list];
    final container = await openShoppingListTab(
      tester,
      clock: clock,
      overrides: [inBackground],
    );
    server.connect(container);
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleJoining(tester);
    container.read(openedShoppingListProvider.notifier).open(_listId);
    await settleJoining(tester);
    return container;
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byType(ShoppingListMemberCircles));
    await settleJoining(tester);
    expect(sheet, findsOneWidget);
  }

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
    await openSheet(tester);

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
    await openTab(tester, listOfAnna(isOffered: true));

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
    await openTab(tester, listOfAnna(isOffered: true));
    await openSheet(tester);

    await tapAndConfirm(tester, find.text(texts.declineOffer));

    expect(server.countOf('$_offerPath/decline'), 1);
    expect(subtitleOf(tester, 'Anna'), texts.owner);
    expect(find.text(texts.acceptOffer), findsNothing);
    expect(find.text(texts.declineOffer), findsNothing);
    expect(badge, findsNothing);
  });

  testWidgets('without a network the recipient still sees the offer but '
      'cannot answer it', (tester) async {
    final container = await openTab(tester, listOfAnna(isOffered: true));
    container.read(networkAvailableProvider.notifier).state = false;
    await settleJoining(tester);
    expect(find.text(translations.offline), findsOneWidget);

    await tester.tap(badge);
    await settleJoining(tester);

    expect(find.text(texts.offerNotice.title(name: 'Anna')), findsOneWidget);
    expect(entry(tester, texts.acceptOffer).isEnabled, isFalse);
    expect(entry(tester, texts.declineOffer).isEnabled, isFalse);
  });

  for (final isOfferedToBen in [false, true]) {
    testWidgets('without a network the owner cannot '
        '${isOfferedToBen ? 'withdraw' : 'make'} an offer', (tester) async {
      final container = await openTab(
        tester,
        ownList(isOfferedToBen: isOfferedToBen),
      );
      container.read(networkAvailableProvider.notifier).state = false;
      await settleJoining(tester);

      await openSheet(tester);

      final button = tester.widget<RoundIconButton>(
        find.ancestor(
          of: isOfferedToBen ? withdrawFromBen : offerToBen,
          matching: find.byType(RoundIconButton),
        ),
      );
      expect(button.onPressed, isNull);
    });
  }

  testWidgets('another member learns nothing of an offer', (tester) async {
    await openTab(tester, listOfAnna(isOffered: false));
    expect(badge, findsNothing);

    await openSheet(tester);

    expect(find.text(texts.offerNotice.title(name: 'Anna')), findsNothing);
    expect(find.text(texts.acceptOffer), findsNothing);
    expect(find.text(texts.declineOffer), findsNothing);
    expect(
      find.descendant(of: sheet, matching: find.byType(RoundIconButton)),
      findsNothing,
    );
  });
}
