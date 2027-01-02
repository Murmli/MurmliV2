import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/account_status/synced_account_status_provider.dart';
import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_provider.dart';
import 'package:app/app/core/purchases/subscription/purchases_account_state.dart';
import 'package:app/app/core/purchases/subscription/subscription_status.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/sharing/text_sharer_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/invite/invite_sheet.dart';
import 'package:app/app/ui_kit/components/qr_code/qr_code_matrix.dart';
import 'package:app/app/ui_kit/components/qr_code/ringed_qr_code.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../../../../../helpers/account_statuses.dart';
import '../../../../../../helpers/page_stack.dart';
import '../../../../../../helpers/reduced_motion.dart';
import '../../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../../credits/widgets/subscription/subscription_test_setup.dart';
import '../../../data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

void main() {
  const invitationsPath = '/v1/scopes/list/invitations';
  final translations = AppLocale.de.buildSync();
  final texts = translations.shoppingList.sharing.invite;
  final restriction = translations.accountRestriction;
  final code = find.byType(RingedQrCode);
  late FakeInvitationServer server;
  late List<(String, Rect?)> sharedTexts;
  late bool canShare;
  late Duration timeWithoutFrames;

  setUp(() {
    server = FakeInvitationServer()
      ..scopes = [listBlock('list', 'Wocheneinkauf')];
    sharedTexts = [];
    canShare = true;
    timeWithoutFrames = Duration.zero;
  });

  Future<ProviderContainer> openTab(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) async {
    tester.view
      ..physicalSize = const Size(400, 1000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final clock = Clock(
      () => tester.binding.clock.now().add(timeWithoutFrames),
    );
    server.clock = clock;
    final container = await openShoppingListTab(
      tester,
      clock: clock,
      overrides: [
        inBackground,
        textSharerProvider.overrideWithValue((text, {origin}) async {
          sharedTexts.add((text, origin));
          return canShare;
        }),
        ...overrides,
      ],
    );
    server.connect(container);
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleJoining(tester);
    return container;
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byTooltip(translations.shoppingList.menu.tooltip));
    await settleJoining(tester);
    await scrollToAndTapText(tester, translations.shoppingList.menu.share);
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.tapAt(const Offset(200, 10));
    await settleJoining(tester);
    expect(find.byType(InviteSheet), findsNothing);
  }

  RingedQrCode shownCode(WidgetTester tester) =>
      tester.widget<RingedQrCode>(code);

  String validFor(int minutes) =>
      texts.validFor(duration: texts.duration.minutes(n: minutes));

  testWidgets('shows the code and sends the same link as text, both with the '
      'remaining time', (tester) async {
    await openTab(tester);

    await openSheet(tester);

    final link = server.createdLinks.single;
    expect(_modulesOf(shownCode(tester).matrix), _modulesOfLink(link));
    expect(shownCode(tester).remainingFraction, closeTo(1, 0.001));
    expect(find.text(validFor(60)), findsNWidgets(2));
    final button = find.widgetWithText(FilledButton, texts.sendLink);
    await tester.tap(button);
    await tester.pump();
    expect(sharedTexts, [(link, tester.getRect(button))]);
  });

  testWidgets('opening it again shows the same code with less time', (
    tester,
  ) async {
    await openTab(tester);
    await openSheet(tester);
    final modules = _modulesOf(shownCode(tester).matrix);
    await closeSheet(tester);
    await tester.pump(const Duration(minutes: 40));

    await openSheet(tester);

    expect(_modulesOf(shownCode(tester).matrix), modules);
    expect(shownCode(tester).remainingFraction, closeTo(1 / 3, 0.01));
    expect(find.text(validFor(20)), findsNWidgets(2));
    expect(server.countOf(invitationsPath), 1);
  });

  testWidgets('without a remembered invitation it creates one, and an older '
      'one stays among the open ones', (tester) async {
    await openTab(tester);
    server.invitationEnds['before-the-restart'] = server.clock.now().add(
      const Duration(minutes: 30),
    );

    await openSheet(tester);

    expect(server.countOf(invitationsPath), 1);
    expect(find.text(texts.open.shown), findsOneWidget);
    expect(find.text(texts.open.other), findsOneWidget);
    expect(find.text(validFor(30)), findsOneWidget);
  });

  testWidgets('an invitation that expires while the sheet is open is '
      'replaced, also with disabled animations', (tester) async {
    disableAnimations(tester);
    final container = await openTab(tester);
    await openSheet(tester);
    final foreground = container.read(appForegroundProvider.notifier)
      ..state = true;
    await settleJoining(tester);
    final modules = _modulesOf(shownCode(tester).matrix);

    await tester.pump(const Duration(minutes: 58, seconds: 30));
    expect(find.text(validFor(2)), findsNWidgets(2));
    await tester.pump(const Duration(minutes: 1, seconds: 30));
    await settleJoining(tester);

    expect(server.createdLinks, hasLength(2));
    expect(_modulesOf(shownCode(tester).matrix), isNot(modules));
    expect(find.text(validFor(60)), findsNWidgets(2));
    foreground.state = false;
    await settleJoining(tester);
  });

  testWidgets('every return to the foreground shows the time left, also when '
      'loading the open invitations fails each time', (tester) async {
    final container = await openTab(tester);
    server.invitationEnds['older'] = server.clock.now().add(
      const Duration(minutes: 30),
    );
    await openSheet(tester);
    server.listInvitations = (_) async => ResponseBody.fromString('', 503);
    final foreground = container.read(appForegroundProvider.notifier);
    Future<void> returnAfter(Duration absence) async {
      foreground.state = false;
      await settleJoining(tester);
      timeWithoutFrames += absence;
      foreground.state = true;
      await settleJoining(tester);
    }

    await returnAfter(const Duration(minutes: 10));
    expect(find.text(texts.errors.load), findsOneWidget);
    expect(find.text(validFor(50)), findsNWidgets(2));
    expect(find.text(validFor(20)), findsOneWidget);
    await returnAfter(const Duration(minutes: 25));

    expect(find.text(texts.errors.load), findsOneWidget);
    expect(find.text(validFor(25)), findsNWidgets(2));
    expect(find.text(texts.open.other), findsNothing);
    foreground.state = false;
    await settleJoining(tester);
  });

  testWidgets('revoking the shown invitation removes its code and offers a '
      'new one', (tester) async {
    await openTab(tester);
    await openSheet(tester);

    await tester.tap(find.byTooltip(texts.open.revoke));
    await settleJoining(tester);

    expect(code, findsNothing);
    expect(find.text(texts.sendLink), findsNothing);
    expect(find.text(texts.open.title), findsNothing);
    expect(server.countOf(invitationsPath), 1);
    await scrollToAndTapText(tester, texts.create);
    expect(
      _modulesOf(shownCode(tester).matrix),
      _modulesOfLink(server.createdLinks.last),
    );
  });

  testWidgets('without a connection a message offers to try again', (
    tester,
  ) async {
    await openTab(tester);
    final createInvitation = server.createInvitation;
    server.createInvitation = (request) async => throw DioException(
      requestOptions: request,
      type: DioExceptionType.connectionError,
    );
    await openSheet(tester);
    expect(find.text(texts.errors.create), findsOneWidget);
    expect(find.text(texts.errors.unanswered), findsOneWidget);

    server.createInvitation = createInvitation;
    await scrollToAndTapText(tester, texts.retry);

    expect(find.text(texts.errors.create), findsNothing);
    expect(code, findsOneWidget);
  });

  final rejections = {
    'account-may-not-share': (
      403,
      const <String, List<String>>{},
      texts.errors.mayNotShare.title,
      texts.errors.mayNotShare.hint,
    ),
    'not-scope-owner': (
      403,
      const <String, List<String>>{},
      texts.errors.notOwner.title,
      texts.errors.notOwner.hint,
    ),
    'invitation-limit-reached': (
      409,
      const <String, List<String>>{},
      texts.errors.limitReached.title,
      texts.errors.limitReached.hint,
    ),
    'rate-limited': (
      429,
      const {
        'retry-after': ['3541'],
      },
      texts.errors.create,
      texts.errors.rateLimitedFor(duration: texts.duration.minutes(n: 60)),
    ),
  };
  for (final MapEntry(key: type, value: (status, headers, title, hint))
      in rejections.entries) {
    testWidgets('the rejection $type has its own message and no error dialog', (
      tester,
    ) async {
      final container = await openTab(tester);
      server.createInvitation = (_) async =>
          problem(status, type, headers: headers);

      await openSheet(tester);

      expect(find.text(title), findsOneWidget);
      expect(find.text(hint), findsOneWidget);
      expect(code, findsNothing);
      expect(container.read(failedApiRequestTraceIdProvider), isNull);
    });
  }

  testWidgets('an account that may not share still sees and revokes an open '
      'invitation, without an offer to create one', (tester) async {
    await openTab(tester);
    server
      ..invitationEnds['older'] = server.clock.now().add(
        const Duration(minutes: 30),
      )
      ..createInvitation = (_) async => problem(403, 'account-may-not-share');

    await openSheet(tester);

    expect(find.text(texts.errors.mayNotShare.title), findsOneWidget);
    expect(find.text(validFor(30)), findsOneWidget);
    expect(find.text(texts.create), findsNothing);
    await tester.tap(find.byTooltip(texts.open.revoke));
    await settleJoining(tester);
    expect(server.invitationEnds, isEmpty);
    expect(find.text(validFor(30)), findsNothing);
  });

  group('an account that may not share', () {
    Future<void> storeStatus(
      WidgetTester tester,
      ProviderContainer container,
      AccountStatus status,
    ) async {
      await storeAccountStatus(tester, container, status, settle: false);
      await settleJoining(tester);
    }

    Future<void> expectWayToCredits(
      WidgetTester tester,
      ProviderContainer container,
      String label,
    ) async {
      await scrollToAndTapText(tester, label);
      expect(find.byType(InviteSheet), findsNothing);
      expect(pageStackOf(container), [HomeRoute.name, CreditsRoute.name]);
    }

    testWidgets('sees why, revokes an open invitation and finds the way to '
        'the subscription, without a request to create one', (tester) async {
      final container = await openTab(tester);
      await storeStatus(tester, container, onlyWritingStatus);
      server.invitationEnds['older'] = server.clock.now().add(
        const Duration(minutes: 30),
      );

      await openSheet(tester);

      expect(find.text(texts.errors.mayNotShare.title), findsOneWidget);
      expect(find.text(restriction.messages.general), findsOneWidget);
      expect(find.text(validFor(30)), findsOneWidget);
      expect(find.text(texts.create), findsNothing);
      expect(find.text(texts.sendLink), findsNothing);
      await tester.tap(find.byTooltip(texts.open.revoke));
      await settleJoining(tester);
      expect(server.invitationEnds, isEmpty);
      expect(find.text(validFor(30)), findsNothing);
      expect(server.countOf(invitationsPath), 0);
      await expectWayToCredits(tester, container, restriction.toSubscription);
    });

    testWidgets('loses the code and the link at once, sees the text of the '
        'current status, and gets only a button once it may share again', (
      tester,
    ) async {
      final container = await openTab(tester);
      await openSheet(tester);
      expect(code, findsOneWidget);

      await storeStatus(tester, container, onlyWritingStatus);

      expect(code, findsNothing);
      expect(find.text(texts.sendLink), findsNothing);
      expect(find.text(restriction.messages.general), findsOneWidget);
      expect(find.text(validFor(60)), findsOneWidget);

      await storeStatus(tester, container, refundLockedStatus);
      expect(find.text(restriction.messages.general), findsNothing);
      expect(find.text(restriction.messages.refundLocked), findsOneWidget);

      await storeStatus(tester, container, creditsStatus);
      expect(find.text(texts.errors.mayNotShare.title), findsNothing);
      expect(code, findsNothing);
      expect(find.text(texts.create), findsOneWidget);
      expect(server.countOf(invitationsPath), 1);
    });

    testWidgets('finds the way to a purchase that still waits', (tester) async {
      final container = await openTab(
        tester,
        overrides: [
          purchaseReporterProvider.overrideWith(
            () => RecordingPurchaseReporter(PurchaseReportProgress.waiting),
          ),
        ],
      );
      await storeStatus(tester, container, readOnlyStatus);

      await openSheet(tester);

      expect(
        find.text(restriction.messages.purchaseConfirming),
        findsOneWidget,
      );
      expect(find.text(restriction.toSubscription), findsNothing);
      await expectWayToCredits(tester, container, restriction.toPurchase);
    });

    testWidgets('can load the open invitations again after a failure', (
      tester,
    ) async {
      final container = await openTab(tester);
      await storeStatus(tester, container, onlyWritingStatus);
      final listInvitations = server.listInvitations;
      server
        ..invitationEnds['older'] = server.clock.now().add(
          const Duration(minutes: 30),
        )
        ..listInvitations = (_) async => ResponseBody.fromString('', 503);
      await openSheet(tester);
      expect(find.text(texts.errors.load), findsOneWidget);
      expect(find.text(texts.errors.mayNotShare.title), findsOneWidget);

      server.listInvitations = listInvitations;
      await scrollToAndTapText(tester, texts.retry);

      expect(find.text(texts.errors.load), findsNothing);
      expect(find.text(validFor(30)), findsOneWidget);
    });

    testWidgets('sees the text of the new status after the server has refused '
        'to share', (tester) async {
      final container = await openTab(tester);
      await storeStatus(tester, container, creditsStatus);
      server.createInvitation = (_) async {
        server.accountStatus = (
          scopeId: 'personal',
          status: refundLockedStatus,
        );
        return problem(403, 'account-may-not-share');
      };

      await openSheet(tester);

      expect(find.text(texts.errors.mayNotShare.title), findsOneWidget);
      expect(find.text(restriction.messages.refundLocked), findsOneWidget);
      expect(find.text(texts.errors.mayNotShare.hint), findsNothing);
      await expectWayToCredits(tester, container, restriction.toSubscription);
    });
  });

  testWidgets('a refusal appears although the new status never reaches the '
      'app, and the sheet goes on', (tester) async {
    await openTab(
      tester,
      overrides: [
        syncedAccountStatusProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
    final createInvitation = server.createInvitation;
    server.createInvitation = (_) async {
      server.accountStatus = (scopeId: 'personal', status: refundLockedStatus);
      return problem(403, 'account-may-not-share');
    };
    await openSheet(tester);
    expect(find.text(texts.errors.mayNotShare.title), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await settleJoining(tester);

    expect(find.text(texts.errors.mayNotShare.title), findsOneWidget);
    expect(find.text(texts.errors.mayNotShare.hint), findsOneWidget);

    server.createInvitation = createInvitation;
    await closeSheet(tester);
    await openSheet(tester);
    expect(code, findsOneWidget);
  });

  testWidgets('a running subscription in the store does not hide that the '
      'server refuses to share', (tester) async {
    final container = await openTab(
      tester,
      overrides: [
        purchasesAccountProvider.overrideWithBuild(
          (ref, notifier) => PurchasesAccountState(
            isSdkUsable: true,
            subscription: RunningSubscription(
              requestedAt: DateTime.utc(2026, 12, 10),
              isCancelled: false,
              endsOrRenewsAt: DateTime.utc(2200),
            ),
          ),
        ),
      ],
    );
    container.listen(purchasesAccountProvider, (_, _) {});
    server.createInvitation = (_) async =>
        problem(403, 'account-may-not-share');

    await openSheet(tester);

    expect(find.text(texts.errors.mayNotShare.title), findsOneWidget);
    expect(find.text(texts.errors.mayNotShare.hint), findsOneWidget);
    expect(code, findsNothing);
  });

  testWidgets('without the remaining time the code has no ring and a message '
      'offers to load it', (tester) async {
    await openTab(tester);
    final listInvitations = server.listInvitations;
    server.listInvitations = (_) async => ResponseBody.fromString('', 503);

    await openSheet(tester);

    expect(shownCode(tester).remainingFraction, isNull);
    expect(find.text(texts.errors.load), findsOneWidget);
    expect(find.text(texts.sendLink), findsOneWidget);
    server.listInvitations = listInvitations;
    await scrollToAndTapText(tester, texts.retry);
    expect(shownCode(tester).remainingFraction, isNotNull);
    expect(server.countOf(invitationsPath), 1);
  });

  testWidgets('a share menu that does not open leaves a message', (
    tester,
  ) async {
    canShare = false;
    await openTab(tester);
    await openSheet(tester);

    await scrollToAndTapText(tester, texts.sendLink);

    expect(find.text(texts.errors.share), findsOneWidget);
    expect(code, findsOneWidget);
  });

  testWidgets('screen readers hear about the code, never the link', (
    tester,
  ) async {
    final semanticsHandle = tester.ensureSemantics();
    await openTab(tester);
    await openSheet(tester);

    expect(find.bySemanticsLabel(texts.qrCode), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('secret|murmli.de')), findsNothing);
    semanticsHandle.dispose();
  });
}

String _modulesOfLink(String link) {
  final image = QrImage(QrCode(payload: QrPayload.fromString(link)));
  return _modulesOf(
    QrCodeMatrix(moduleCount: image.moduleCount, isDark: image.isDark),
  );
}

String _modulesOf(QrCodeMatrix matrix) => [
  for (var row = 0; row < matrix.moduleCount; row++)
    for (var column = 0; column < matrix.moduleCount; column++)
      matrix.isDark(row, column) ? '1' : '0',
].join();
