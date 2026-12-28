import 'dart:async';

import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/features/shopping_list/join_list_page.dart';
import 'package:app/app/features/shopping_list/providers/sharing/app_settings_opener_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:app/app/features/shopping_list/views/sharing/invitation_scan_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../../helpers/fakes/mobile_scanner.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final translations = AppLocale.de.buildSync().shoppingList;
  final scan = translations.sharing.scan;
  final sheet = find.byType(InvitationScanView);
  final linkField = find.descendant(
    of: sheet,
    matching: find.byType(TextField),
  );
  final invitationText = find.text(
    translations.sharing.join.invitation(owner: 'Anna', list: 'Wocheneinkauf'),
  );
  late FakeCamera camera;
  late FakeInvitationServer server;
  late int settingsOpenedCount;

  setUp(() {
    camera = FakeCamera.install();
    server = FakeInvitationServer();
    settingsOpenedCount = 0;
  });

  Future<ProviderContainer> openScanSheet(
    WidgetTester tester, {
    bool isForeground = true,
  }) async {
    final container = await openShoppingListTab(
      tester,
      overrides: [
        appSettingsOpenerProvider.overrideWithValue(
          () async => settingsOpenedCount++,
        ),
      ],
    );
    server.connect(container);
    container.read(appForegroundProvider.notifier).state = isForeground;
    await tester.tap(find.text(translations.lists.headerTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.text(translations.lists.joinList));
    await settleJoining(tester);
    expect(sheet, findsOneWidget);
    return container;
  }

  Future<void> showCode(WidgetTester tester, String code) async {
    camera.showCode(code);
    await settleJoining(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settleJoining(tester);
  }

  Future<void> pasteLink(WidgetTester tester, String text) async {
    await tester.enterText(linkField, text);
    await tester.pump();
  }

  Future<void> setForeground(
    WidgetTester tester,
    ProviderContainer container, {
    required bool isForeground,
  }) async {
    container.read(appForegroundProvider.notifier).state = isForeground;
    await settleJoining(tester);
  }

  Future<void> leaveAndReturn(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await setForeground(tester, container, isForeground: false);
    await setForeground(tester, container, isForeground: true);
  }

  void expectPreviewShownOnce(ProviderContainer container) {
    expect(invitationText.hitTestable(), findsOneWidget);
    expect(sheet, findsNothing);
    expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
    expect(server.countOf(previewPath), 1);
    expect(camera.isOn, isFalse);
  }

  group('scanning', () {
    testWidgets('an invitation seen several times closes the sheet and opens '
        'its preview once', (tester) async {
      final container = await openScanSheet(tester);
      expect(camera.isOn, isTrue);

      camera
        ..showCode(invitationLink)
        ..showCode(invitationLink);
      await tester.pump(const Duration(milliseconds: 50));
      camera.showCode(invitationLink);
      await settleJoining(tester);

      expectPreviewShownOnce(container);
    });

    testWidgets('a foreign code shows a hint and never reaches the log, the '
        'next invitation still counts', (tester) async {
      final container = await openScanSheet(tester);

      await showCode(tester, 'https://example.org/foreign');

      expect(find.text(scan.invalidLink), findsOneWidget);
      expect(camera.isOn, isTrue);
      expect(container.read(pendingInvitationProvider), isNull);
      await showCode(tester, invitationLink);
      expectPreviewShownOnce(container);
      final log = container
          .read(talkerProvider)
          .history
          .map((entry) => entry.generateTextMessage())
          .join('\n');
      expect(log, isNot(contains('example.org/foreign')));
      expect(log, isNot(contains(invitationSecret)));
    });

    testWidgets('a code seen while the sheet closes does nothing', (
      tester,
    ) async {
      final container = await openScanSheet(tester);

      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 50));
      expect(sheet, findsOneWidget);
      await showCode(tester, invitationLink);

      expect(sheet, findsNothing);
      expect(container.read(pendingInvitationProvider), isNull);
      expect(pageStackOf(container), [HomeRoute.name]);
      expect(camera.isOn, isFalse);
    });
  });

  group('pasting', () {
    testWidgets('a link with spaces around it leads to its preview, also '
        'after a double tap', (tester) async {
      final container = await openScanSheet(tester);

      await pasteLink(tester, '  $invitationLink\t ');
      await tester.tap(find.text(scan.proceed));
      await tester.tap(find.text(scan.proceed), warnIfMissed: false);
      await settleJoining(tester);

      expectPreviewShownOnce(container);
    });

    testWidgets('another text shows an error at the field until the text '
        'changes', (tester) async {
      final container = await openScanSheet(tester);

      await pasteLink(tester, 'https://example.org');
      await tapText(tester, scan.proceed);

      expect(find.text(scan.invalidLink), findsOneWidget);
      expect(find.text(scan.hint), findsOneWidget);
      expect(container.read(pendingInvitationProvider), isNull);

      await pasteLink(tester, 'https://example.or');
      expect(find.text(scan.invalidLink), findsNothing);
    });
  });

  group('pasting in landscape above the keyboard', () {
    for (final (size, keyboardHeight) in const [
      (Size(667, 375), 200.0),
      (Size(844, 390), 210.0),
    ]) {
      testWidgets('shows the field and its error at ${size.width} x '
          '${size.height}', (tester) async {
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final container = await openScanSheet(tester);
        final visibleArea =
            Offset.zero & Size(size.width, size.height - keyboardHeight);

        await tester.ensureVisible(linkField);
        await tester.tap(linkField);
        tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
        await settleJoining(tester);
        expect(tester.takeException(), isNull);
        expect(linkField.hitTestable(), findsOneWidget);
        expect(
          visibleArea.expandToInclude(tester.getRect(linkField)),
          visibleArea,
        );

        await pasteLink(tester, 'https://example.org');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        tester.view.resetViewInsets();
        await settleJoining(tester);
        expect(find.text(scan.invalidLink).hitTestable(), findsOneWidget);

        await pasteLink(tester, invitationLink);
        await tester.ensureVisible(find.text(scan.proceed));
        await tapText(tester, scan.proceed);
        expect(tester.takeException(), isNull);
        expectPreviewShownOnce(container);
      });
    }
  });

  testWidgets('an invitation from outside closes the sheet and opens its '
      'preview', (tester) async {
    final container = await openScanSheet(tester);

    await receiveInvitation(tester, container);

    expectPreviewShownOnce(container);
  });

  group('without a camera image', () {
    testWidgets('a denied camera is explained, and pasting still works', (
      tester,
    ) async {
      camera.startError = MobileScannerErrorCode.permissionDenied;
      final container = await openScanSheet(tester);

      expect(find.text(scan.permissionDenied.title), findsOneWidget);
      expect(find.text(scan.hint), findsNothing);

      await pasteLink(tester, invitationLink);
      await tapText(tester, scan.proceed);
      expectPreviewShownOnce(container);
    });

    testWidgets('the return from the settings starts a denied camera once', (
      tester,
    ) async {
      camera.startError = MobileScannerErrorCode.permissionDenied;
      final container = await openScanSheet(tester);

      await tapText(tester, scan.permissionDenied.openSettings);
      expect(settingsOpenedCount, 1);
      expect(camera.startCount, 1);
      camera.startError = null;
      await leaveAndReturn(tester, container);

      expect(camera.startCount, 2);
      expect(camera.isOn, isTrue);
      expect(find.text(scan.permissionDenied.title), findsNothing);
      await showCode(tester, invitationLink);
      expectPreviewShownOnce(container);
    });

    testWidgets('a denied camera stays off when the person returns without '
        'a new visit to the settings', (tester) async {
      camera.startError = MobileScannerErrorCode.permissionDenied;
      final container = await openScanSheet(tester);

      await leaveAndReturn(tester, container);
      expect(camera.startCount, 1);

      await tapText(tester, scan.permissionDenied.openSettings);
      await leaveAndReturn(tester, container);
      await leaveAndReturn(tester, container);
      expect(camera.startCount, 2);
      expect(find.text(scan.permissionDenied.title), findsOneWidget);
    });

    testWidgets('a denied camera stays explained and off after a rotation', (
      tester,
    ) async {
      camera.startError = MobileScannerErrorCode.permissionDenied;
      final container = await openScanSheet(tester);

      camera.rotate();
      await settleJoining(tester);
      expect(find.text(scan.permissionDenied.title), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await leaveAndReturn(tester, container);
      expect(camera.startCount, 1);
    });

    testWidgets('a camera that fails starts again on request', (tester) async {
      camera.startError = MobileScannerErrorCode.genericError;
      await openScanSheet(tester);
      expect(find.text(scan.failed.title), findsOneWidget);
      camera.startError = null;

      await tapText(tester, translations.sharing.join.retry);

      expect(camera.isOn, isTrue);
      expect(find.text(scan.failed.title), findsNothing);
      expect(find.text(scan.hint), findsOneWidget);
    });

    testWidgets('a device without a camera offers only pasting', (
      tester,
    ) async {
      camera.startError = MobileScannerErrorCode.unsupported;
      await openScanSheet(tester);

      expect(find.text(scan.unavailable.title), findsOneWidget);
      expect(find.text(translations.sharing.join.retry), findsNothing);
      expect(find.text(scan.permissionDenied.openSettings), findsNothing);
      expect(linkField, findsOneWidget);
    });
  });

  group('the camera', () {
    testWidgets('is off in the background and on again afterwards', (
      tester,
    ) async {
      final container = await openScanSheet(tester);

      await setForeground(tester, container, isForeground: false);
      expect(camera.isOn, isFalse);

      await setForeground(tester, container, isForeground: true);
      expect(camera.isOn, isTrue);
    });

    testWidgets('stays off for a sheet opened in the background until the '
        'person returns', (tester) async {
      final container = await openScanSheet(tester, isForeground: false);
      expect(camera.startCount, 0);

      await setForeground(tester, container, isForeground: true);
      expect(camera.isOn, isTrue);
    });

    testWidgets('goes off when its start ends in the background', (
      tester,
    ) async {
      final startGate = camera.startGate = Completer<void>();
      final container = await openScanSheet(tester);

      await setForeground(tester, container, isForeground: false);
      startGate.complete();
      await settleJoining(tester);

      expect(camera.isOn, isFalse);
    });

    testWidgets('starts only once when the person returns during its start', (
      tester,
    ) async {
      final startGate = camera.startGate = Completer<void>();
      final container = await openScanSheet(tester);

      await leaveAndReturn(tester, container);
      startGate.complete();
      await settleJoining(tester);

      expect(camera.startCount, 1);
      expect(camera.isOn, isTrue);
    });

    testWidgets('goes off when the sheet closes during its start', (
      tester,
    ) async {
      final startGate = camera.startGate = Completer<void>();
      await openScanSheet(tester);

      await tester.tapAt(const Offset(5, 5));
      await settleJoining(tester);
      expect(sheet, findsNothing);
      startGate.complete();
      await settleJoining(tester);

      expect(camera.isOn, isFalse);
    });
  });

  group('a page that replaces the tabs', () {
    Future<void> expectOnlyPage(
      WidgetTester tester,
      ProviderContainer container,
      String pageName,
    ) async {
      await showCode(tester, invitationLink);

      expect(tester.takeException(), isNull);
      expect(sheet, findsNothing);
      expect(camera.isOn, isFalse);
      expect(pageStackOf(container), [pageName]);
      expect(find.byType(JoinListPage), findsNothing);
      expect(container.read(pendingInvitationProvider), isNull);
    }

    testWidgets('after a sign-out takes the sheet and its camera along', (
      tester,
    ) async {
      final container = await openScanSheet(tester);

      await tester.runAsync(
        container.read(signedInAccountProvider.notifier).signOut,
      );
      await settleJoining(tester);

      await expectOnlyPage(tester, container, OnboardingRoute.name);
    });

    testWidgets('for a name step takes the sheet and its camera along', (
      tester,
    ) async {
      final container = await openScanSheet(tester);

      final database = container.read(appDatabaseProvider);
      await tester.runAsync(
        () => database
            .update(database.accountProfiles)
            .write(
              const AccountProfilesCompanion(
                displayNameConfirmed: Value(false),
              ),
            ),
      );
      await settleJoining(tester);

      await expectOnlyPage(tester, container, DisplayNameRoute.name);
    });
  });
}
