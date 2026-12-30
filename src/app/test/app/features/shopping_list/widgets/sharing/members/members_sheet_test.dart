import 'dart:async';

import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/membership_change_view.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/invite/invite_sheet.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/members/members_sheet.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/qr_code/ringed_qr_code.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock, otherMember;

const _listId = 'list';
const _listName = 'Wocheneinkauf';
const _otherListName = 'Party';
const _leavePath = '/v1/scopes/$_listId/leave';
const _endSharingPath = '/v1/scopes/$_listId/end-sharing';
const _removePath = '/v1/scopes/$_listId/members/ben';
const _invitationsPath = '/v1/scopes/$_listId/invitations';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;
  final texts = shoppingList.sharing.members;
  final sheet = find.byType(MembersSheet);
  final dialog = find.byType(MembershipChangeView);
  late FakeInvitationServer server;

  setUp(() => server = FakeInvitationServer());

  Map<String, Object?> sharedList({required bool isOwner}) => listBlock(
    _listId,
    _listName,
    ownRole: isOwner ? 'owner' : 'member',
    otherMembers: [
      if (!isOwner) otherMember('anna', 'Anna', role: 'owner'),
      otherMember('ben', 'Ben'),
    ],
  );

  Future<void> syncNow(WidgetTester tester, ProviderContainer container) async {
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleJoining(tester);
  }

  Future<ProviderContainer> openTab(
    WidgetTester tester, {
    required bool isOwner,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clock = Clock(tester.binding.clock.now);
    server
      ..clock = clock
      ..scopes = [
        sharedList(isOwner: isOwner),
        listBlock('other-list', _otherListName),
      ];
    final container = await openShoppingListTab(
      tester,
      clock: clock,
      overrides: [inBackground],
    );
    server.connect(container);
    await syncNow(tester, container);
    container.read(openedShoppingListProvider.notifier).open(_listId);
    await settleJoining(tester);
    return container;
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byType(ShoppingListMemberCircles));
    await settleJoining(tester);
    expect(sheet, findsOneWidget);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(
      find.descendant(of: dialog, matching: find.byType(FilledButton)),
    );
    await settleJoining(tester);
  }

  Future<void> removeBen(WidgetTester tester) async {
    await tester.tap(find.byTooltip(texts.remove(name: 'Ben')));
    await settleJoining(tester);
    await confirm(tester);
  }

  void expectOpenedList(String name) => expect(
    find.descendant(of: find.byType(HomeHeader), matching: find.text(name)),
    findsOneWidget,
  );

  void expectNoNotice(ProviderContainer container) {
    expect(container.read(openedShoppingListProvider).notice, isNull);
    expect(find.byType(ShoppingListSwitcherView), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  }

  void expectSwitcherWithNotice() {
    expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
    expect(
      find.text(shoppingList.lists.unavailable(name: _listName)),
      findsOneWidget,
    );
  }

  bool isEnabled(WidgetTester tester, String title) => tester
      .widget<ListEntry>(
        find.ancestor(of: find.text(title), matching: find.byType(ListEntry)),
      )
      .isEnabled;

  testWidgets('the owner sees who is who and may invite, remove, end the '
      'sharing and delete the list, but not leave it', (tester) async {
    await openTab(tester, isOwner: true);

    await openSheet(tester);

    expect(find.text('Ben'), findsOneWidget);
    expect(find.text(texts.ownOwner), findsOneWidget);
    expect(find.byTooltip(texts.remove(name: 'Ben')), findsOneWidget);
    expect(find.byTooltip(texts.remove(name: 'Me')), findsNothing);
    for (final action in [
      texts.invite,
      texts.endSharing,
      shoppingList.menu.deleteList,
    ]) {
      expect(isEnabled(tester, action), isTrue, reason: action);
    }
    expect(find.text(texts.leave), findsNothing);
  });

  testWidgets('a member sees who is who and may only leave', (tester) async {
    await openTab(tester, isOwner: false);
    await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
    await settleJoining(tester);

    await scrollToAndTapText(tester, shoppingList.menu.members);

    expect(find.text('Anna'), findsOneWidget);
    expect(find.text(texts.owner), findsOneWidget);
    expect(find.text(texts.own), findsOneWidget);
    expect(isEnabled(tester, texts.leave), isTrue);
    for (final ownerAction in [
      texts.invite,
      texts.endSharing,
      shoppingList.menu.deleteList,
    ]) {
      expect(find.text(ownerAction), findsNothing, reason: ownerAction);
    }
    expect(
      find.descendant(of: sheet, matching: find.byType(RoundIconButton)),
      findsNothing,
    );
  });

  for (final (isOwner, actions) in [
    (true, [texts.invite, texts.endSharing]),
    (false, [texts.leave]),
  ]) {
    testWidgets('without a network the members stay readable and changing '
        'them is disabled for ${isOwner ? 'the owner' : 'a member'}', (
      tester,
    ) async {
      final container = await openTab(tester, isOwner: isOwner);
      container.read(networkAvailableProvider.notifier).state = false;
      await settleJoining(tester);

      await openSheet(tester);

      expect(find.text('Ben'), findsOneWidget);
      expect(find.text(texts.offline.title), findsOneWidget);
      for (final action in actions) {
        expect(isEnabled(tester, action), isFalse, reason: action);
      }
      for (final button in tester.widgetList<RoundIconButton>(
        find.descendant(of: sheet, matching: find.byType(RoundIconButton)),
      )) {
        expect(button.onPressed, isNull);
      }
    });
  }

  testWidgets('the owner of a shared list invites a third person', (
    tester,
  ) async {
    await openTab(tester, isOwner: true);
    await openSheet(tester);

    await scrollToAndTapText(tester, texts.invite);

    expect(find.byType(InviteSheet), findsOneWidget);
    expect(find.byType(RingedQrCode), findsOneWidget);
    expect(server.countOf(_invitationsPath), 1);
  });

  testWidgets('removing a member ends the shown invitation, so inviting again '
      'creates a new one', (tester) async {
    await openTab(tester, isOwner: true);
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.invite);
    await tester.tapAt(const Offset(200, 10));
    await settleJoining(tester);

    await removeBen(tester);

    expect(server.countOf(_removePath, method: 'DELETE'), 1);
    expect(dialog, findsNothing);
    expect(find.text('Ben'), findsNothing);
    expect(find.text(texts.alone), findsOneWidget);
    expect(find.text(texts.endSharing), findsNothing);
    await scrollToAndTapText(tester, texts.invite);
    expect(server.countOf(_invitationsPath), 2);
    expect(find.byType(RingedQrCode), findsOneWidget);
  });

  testWidgets('the question before removing or ending the sharing says that '
      'the open invitations end, and cancelling requests nothing', (
    tester,
  ) async {
    await openTab(tester, isOwner: true);
    await openSheet(tester);

    await tester.tap(find.byTooltip(texts.remove(name: 'Ben')));
    await settleJoining(tester);
    expect(find.text(texts.removeDialog.message), findsOneWidget);
    expect(texts.removeDialog.message, contains('Einladungen enden'));
    await scrollToAndTapText(tester, texts.cancel);
    await scrollToAndTapText(tester, texts.endSharing);
    expect(find.text(texts.endSharingDialog.message), findsOneWidget);
    expect(texts.endSharingDialog.message, contains('Einladungen enden'));
    await scrollToAndTapText(tester, texts.cancel);

    expect(server.countOf(_endSharingPath), 0);
    expect(server.countOf(_removePath, method: 'DELETE'), 0);
    expect(sheet, findsOneWidget);
  });

  testWidgets('ending the sharing keeps the list for its owner', (
    tester,
  ) async {
    await openTab(tester, isOwner: true);
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.endSharing);

    await confirm(tester);

    expect(server.countOf(_endSharingPath), 1);
    expect(dialog, findsNothing);
    expect(find.text(texts.alone), findsOneWidget);
    expect(find.byType(ShoppingListMemberCircles), findsNothing);
    expectOpenedList(_listName);
  });

  for (final hasNetwork in [true, false]) {
    testWidgets('the owner deletes the list for everyone instead of leaving it '
        '${hasNetwork ? 'with' : 'without'} a network', (tester) async {
      final container = await openTab(tester, isOwner: true);
      container.read(networkAvailableProvider.notifier).state = hasNetwork;
      await settleJoining(tester);
      await openSheet(tester);

      await scrollToAndTapText(tester, shoppingList.menu.deleteList);

      final deleteDialog = shoppingList.menu.deleteListDialog;
      expect(sheet, findsNothing);
      expect(find.text(deleteDialog.sharedMessage(n: 0)), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, deleteDialog.confirm));
      await settleShoppingWrite(tester);
      expectOpenedList(_otherListName);
      expectNoNotice(container);
      expect(
        await readSyncCommandKinds(
          tester,
          container.read(appDatabaseProvider),
          recordId: _listId,
        ),
        ['delete'],
      );
    });
  }

  testWidgets('a list that someone else takes over while its deletion is '
      'being confirmed stays opened with a message', (tester) async {
    final container = await openTab(tester, isOwner: true);
    await openSheet(tester);
    await scrollToAndTapText(tester, shoppingList.menu.deleteList);
    server.scopes = [sharedList(isOwner: false)];
    await syncNow(tester, container);

    await tester.tap(
      find.widgetWithText(
        FilledButton,
        shoppingList.menu.deleteListDialog.confirm,
      ),
    );
    await settleShoppingWrite(tester);

    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(texts.ended.notOwner.message),
      ),
      findsOneWidget,
    );
    expectOpenedList(_listName);
  });

  testWidgets('leaving closes the sheets, opens the next list and shows no '
      'notice', (tester) async {
    final container = await openTab(tester, isOwner: false);
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.leave);

    await confirm(tester);

    expect(server.countOf(_leavePath), 1);
    expect(sheet, findsNothing);
    expect(dialog, findsNothing);
    expectOpenedList(_otherListName);
    expectNoNotice(container);
  });

  testWidgets('leaving on another device closes the open sheets of the list '
      'without a notice', (tester) async {
    final container = await openTab(tester, isOwner: false);
    await openSheet(tester);
    server.takeList(_listId, removedByOwnAccount: true);

    await syncNow(tester, container);

    expect(sheet, findsNothing);
    expectOpenedList(_otherListName);
    expectNoNotice(container);
  });

  testWidgets('when the owner ends the sharing, the open sheets of a member '
      'close and the notice appears', (tester) async {
    final container = await openTab(tester, isOwner: false);
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.leave);
    server.takeList(_listId, removedByOwnAccount: false);

    await syncNow(tester, container);

    expect(dialog, findsNothing);
    expect(sheet, findsNothing);
    expectSwitcherWithNotice();
  });

  testWidgets('when the last member leaves, the open sheet of the owner stays '
      'and says so', (tester) async {
    final container = await openTab(tester, isOwner: true);
    await openSheet(tester);
    server.scopes = [listBlock(_listId, _listName)];

    await syncNow(tester, container);

    expect(find.text(texts.alone), findsOneWidget);
    expect(find.text('Ben'), findsNothing);
    expect(find.text(texts.endSharing), findsNothing);
    expect(isEnabled(tester, texts.invite), isTrue);
  });

  testWidgets('without a successful sync the person stays a member, learns '
      'why and can go on with the list', (tester) async {
    await openTab(tester, isOwner: false);
    server.scopes = null;
    await tester.enterText(find.byType(TextField), 'Apfel');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settleJoining(tester);
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.leave);

    await confirm(tester);

    expect(server.countOf(_leavePath), 0);
    expect(find.text(texts.errors.notSynced.title), findsOneWidget);
    await scrollToAndTapText(tester, texts.cancel);
    await tester.tapAt(const Offset(200, 10));
    await settleJoining(tester);
    expect(sheet, findsNothing);
    expectOpenedList(_listName);
    expect(find.text('Apfel'), findsOneWidget);
  });

  testWidgets('a request without an answer blocks the list for at most 60 '
      'seconds, then a message frees it', (tester) async {
    final container = await openTab(tester, isOwner: false);
    server.leaveList = (_) => Completer<ResponseBody>().future;
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.leave);
    await confirm(tester);
    expect(find.text(texts.requesting), findsOneWidget);

    await tester.tap(find.text(texts.cancel));
    await tester.tapAt(const Offset(200, 10));
    await tester.binding.handlePopRoute();
    await settleJoining(tester);
    expect(dialog, findsOneWidget);

    await tester.pump(const Duration(seconds: 60));
    await settleJoining(tester);

    expect(find.text(texts.errors.unanswered.title), findsOneWidget);
    expect(container.read(failedApiRequestTraceIdProvider), isNull);
    await scrollToAndTapText(tester, texts.cancel);
    expect(dialog, findsNothing);
    expectOpenedList(_listName);
  });

  testWidgets('a leave that worked without an answer says that it may have '
      'worked, and then closes with the list', (tester) async {
    final container = await openTab(tester, isOwner: false);
    final leaveList = server.leaveList;
    server.leaveList = (request) async {
      await leaveList(request);
      throw DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      );
    };
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.leave);
    final syncGate = server.syncGate = Completer();

    await confirm(tester);

    expect(find.text(texts.errors.unanswered.title), findsOneWidget);
    expect(find.text(texts.errors.unanswered.leaveHint), findsOneWidget);
    syncGate.complete();
    await settleJoining(tester);
    expect(dialog, findsNothing);
    expect(sheet, findsNothing);
    expectOpenedList(_otherListName);
    expectNoNotice(container);
  });

  testWidgets('a failed leave whose list disappears under another page is '
      'closed on the return', (tester) async {
    final container = await openTab(tester, isOwner: false);
    server.leaveList = (_) async {
      server.takeList(_listId, removedByOwnAccount: true);
      return ResponseBody.fromString('', 503);
    };
    await openSheet(tester);
    await scrollToAndTapText(tester, texts.leave);
    final syncGate = server.syncGate = Completer();
    await confirm(tester);
    expect(find.text(texts.errors.failed.title), findsOneWidget);
    final router = container.read(appRouterProvider);
    unawaited(router.push(const SettingsRoute()));
    await settleJoining(tester);

    syncGate.complete();
    await settleJoining(tester);
    unawaited(router.maybePop());
    await settleJoining(tester);

    expect(dialog, findsNothing);
    expectOpenedList(_otherListName);
    expectNoNotice(container);
  });

  group('a change that finishes under', () {
    late Completer<void> gate;

    Future<ProviderContainer> endSharingUntilGate(WidgetTester tester) async {
      gate = Completer();
      final endSharing = server.endSharing;
      server.endSharing = (request) async {
        await gate.future;
        return endSharing(request);
      };
      final container = await openTab(tester, isOwner: true);
      await openSheet(tester);
      await scrollToAndTapText(tester, texts.endSharing);
      await confirm(tester);
      expect(find.text(texts.requesting), findsOneWidget);
      return container;
    }

    Future<void> expectClosedDialogOverSheet(WidgetTester tester) async {
      await settleJoining(tester);
      expect(dialog, findsNothing);
      expect(sheet, findsOneWidget);
      expect(find.text(texts.alone), findsOneWidget);
    }

    testWidgets('another page closes its dialog on the return', (tester) async {
      final container = await endSharingUntilGate(tester);
      final router = container.read(appRouterProvider);
      unawaited(router.push(const SettingsRoute()));
      await settleJoining(tester);

      gate.complete();
      await settleJoining(tester);
      unawaited(router.maybePop());

      await expectClosedDialogOverSheet(tester);
    });

    testWidgets('another dialog closes its own on the return', (tester) async {
      await endSharingUntilGate(tester);
      final context = tester.element(dialog);
      unawaited(
        showMessageDialog(
          context,
          icon: Symbols.info_rounded,
          title: 'Fehler',
          message: 'Support-Code',
          confirmLabel: 'Verstanden',
        ),
      );
      await settleJoining(tester);

      gate.complete();
      await settleJoining(tester);
      expect(dialog, findsOneWidget);
      await scrollToAndTapText(tester, 'Verstanden');

      await expectClosedDialogOverSheet(tester);
    });
  });

  testWidgets('someone who no longer owns the list learns it, and the sheet '
      'then offers what a member may do', (tester) async {
    final container = await openTab(tester, isOwner: true);
    server.removeMember = (_) async {
      server.scopes = [sharedList(isOwner: false)];
      return problem(403, 'not-scope-owner');
    };
    await openSheet(tester);

    await removeBen(tester);

    expect(find.text(texts.ended.notOwner.title), findsOneWidget);
    expect(container.read(failedApiRequestTraceIdProvider), isNull);
    await scrollToAndTapText(tester, texts.close);
    expect(dialog, findsNothing);
    expect(find.text(texts.invite), findsNothing);
    expect(find.text(texts.leave), findsOneWidget);
  });
}
