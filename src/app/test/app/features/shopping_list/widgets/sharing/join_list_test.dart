import 'dart:async';
import 'dart:io';

import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:app/app/features/shopping_list/join_list_page.dart';
import 'package:app/app/features/shopping_list/models/sharing/join_list_state.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/ready_shopping_lists_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_lists_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/join_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:app/app/features/shopping_list/widgets/screen/shopping_list_screen.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/account_profiles.dart';
import '../../../../../helpers/authentication.dart';
import '../../../../../helpers/pump/pump_app.dart';
import '../../../../../helpers/shopping_list/invitations.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../../core/sync/sync_test_setup.dart';
import '../../data/lists/drift_shopping_list_repository_test.dart'
    show itemRecord, listBlock;

void main() {
  final translations = AppLocale.de.buildSync().shoppingList.sharing.join;
  final errors = translations.errors;
  final joinedList = listBlock('joined', 'Wocheneinkauf', ownRole: 'member');
  final invitationText = find.text(
    translations.invitation(owner: 'Anna', list: 'Wocheneinkauf'),
  );
  late FakeInvitationServer server;

  setUp(() => server = FakeInvitationServer());

  Future<ProviderContainer> pumpHome(
    WidgetTester tester, {
    AccountProfile? profile = confirmedProfile,
    List<Override> overrides = const [],
  }) async {
    final container = await pumpApp(
      tester,
      signedInAccount: shoppingListTestAccount,
      profile: profile,
      overrides: [inBackground, ...overrides],
    );
    server.connect(container);
    return container;
  }

  Future<ProviderContainer> openPreview(WidgetTester tester) async {
    final container = await pumpHome(tester);
    await receiveInvitation(tester, container);
    return container;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settleJoining(tester);
  }

  Future<void> runRound(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleJoining(tester);
  }

  void expectJoinedListShown(ProviderContainer container) {
    expect(pageStackOf(container), [HomeRoute.name]);
    expect(find.byType(JoinListPage), findsNothing);
    expect(find.byType(ShoppingListScreen), findsOneWidget);
    expect(find.text('Wocheneinkauf'), findsOneWidget);
    expect(container.read(openedShoppingListProvider).listId, 'joined');
    expect(container.read(pendingInvitationProvider), isNull);
  }

  group('joining', () {
    testWidgets('shows the invitation first and opens the list after the '
        'confirmation, the own list keeps its items', (tester) async {
      final container = await pumpHome(tester);
      server.scopes = [
        listBlock('own', 'Eigene', items: [itemRecord('milk')]),
      ];
      await runRound(tester, container);
      expect(container.read(openedShoppingListProvider).listId, 'own');

      await receiveInvitation(tester, container);
      expect(invitationText, findsOneWidget);
      expect(server.countOf(joinPath), 0);
      server.scopes = [joinedList];
      await tapText(tester, translations.confirm);

      expectJoinedListShown(container);
      expect([
        for (final list in container.read(readyShoppingListsProvider)!)
          (list.id, list.itemCount, list.isOwned),
      ], unorderedEquals([('own', 1, true), ('joined', 0, false)]));
    });

    testWidgets('names no list when it has no name', (tester) async {
      server.preview = (_) async => invitationPreview(listName: '');

      await openPreview(tester);

      expect(
        find.text(translations.invitationWithoutName(owner: 'Anna')),
        findsOneWidget,
      );
    });

    testWidgets('a member gets to the list without a confirmation', (
      tester,
    ) async {
      server
        ..preview = ((_) async => invitationPreview(isMember: true))
        ..scopes = [joinedList];

      final container = await openPreview(tester);

      expectJoinedListShown(container);
    });

    testWidgets('a member whose list is already open gets there without '
        'waiting for a round', (tester) async {
      server
        ..preview = ((_) async => invitationPreview(isMember: true))
        ..scopes = [joinedList];
      final container = await pumpHome(tester);
      await runRound(tester, container);
      expect(container.read(openedShoppingListProvider).listId, 'joined');

      final syncGate = server.syncGate = Completer();
      await receiveInvitation(tester, container);

      expectJoinedListShown(container);
      syncGate.complete();
      await settleJoining(tester);
    });

    testWidgets('waits for a list that the round has stored and the app has '
        'not read yet', (tester) async {
      Completer<void>? readGate;
      final container = await pumpHome(
        tester,
        overrides: [
          shoppingListsProvider.overrideWith(
            (ref) => ref
                .watch(shoppingListRepositoryProvider)
                .watchLists()
                .asyncMap((lists) async {
                  await readGate?.future;
                  return lists;
                }),
          ),
        ],
      );
      await receiveInvitation(tester, container);
      server.scopes = [joinedList];
      final gate = readGate = Completer();

      await tapText(tester, translations.confirm);
      expect(find.text(translations.joined.loading), findsOneWidget);
      expect(find.text(translations.joined.delayed), findsNothing);
      gate.complete();
      await settleJoining(tester);

      expectJoinedListShown(container);
    });

    testWidgets('two quick taps join once', (tester) async {
      final container = await openPreview(tester);
      final answer = Completer<ResponseBody>();
      server.join = (_) => answer.future;

      await tester.tap(find.text(translations.confirm));
      await tester.tap(find.text(translations.confirm));
      await pumpBounded(tester);

      expect(server.countOf(joinPath), 1);
      expect(container.read(pendingInvitationProvider), isNotNull);
      answer.complete(problem(410, 'invitation-expired'));
      await settleJoining(tester);
    });

    testWidgets('a failed round after joining says that the list follows, and '
        'a later round opens it', (tester) async {
      final container = await openPreview(tester);

      await tapText(tester, translations.confirm);
      expect(find.text(translations.joined.delayed), findsOneWidget);
      expect(container.read(pendingInvitationProvider), isNull);

      server.scopes = [];
      await runRound(tester, container);
      expect(find.text(translations.joined.delayed), findsOneWidget);
      server.scopes = [joinedList];
      await runRound(tester, container);

      expectJoinedListShown(container);
    });

    testWidgets('a page closed while the list is delayed does not lead to the '
        'tab later, but the list is opened there', (tester) async {
      final container = await openPreview(tester);
      await tapText(tester, translations.confirm);

      await tapText(tester, translations.close);
      expect(find.byType(JoinListPage), findsNothing);
      server.scopes = [joinedList];
      await runRound(tester, container);

      expect(find.byType(ShoppingListScreen), findsNothing);
      expect(container.read(openedShoppingListProvider).listId, 'joined');
    });
  });

  group('an invitation above a sheet', () {
    final shoppingList = AppLocale.de.buildSync().shoppingList;

    Future<ProviderContainer> openEditor(WidgetTester tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      server.connect(container);
      await openShoppingItemEditorFromList(tester, 'Joghurt');
      await tester.enterText(
        find.widgetWithText(TextField, 'Joghurt'),
        'Naturjoghurt',
      );
      await receiveInvitation(tester, container);
      expect(invitationText.hitTestable(), findsOneWidget);
      return container;
    }

    testWidgets('leads back to the sheet and its input when it is left', (
      tester,
    ) async {
      final container = await openEditor(tester);

      await tapText(tester, translations.cancel);

      expect(pageStackOf(container), [HomeRoute.name]);
      expect(find.text('Naturjoghurt').hitTestable(), findsOneWidget);
    });

    testWidgets('closes the sheet when it leads to the joined list', (
      tester,
    ) async {
      final container = await openEditor(tester);
      server.scopes = [joinedList];

      await tapText(tester, translations.confirm);

      expectJoinedListShown(container);
      expect(find.text(shoppingList.editor.title), findsNothing);
    });

    testWidgets('closes the list switcher when it leads to the joined list', (
      tester,
    ) async {
      final container = await openShoppingListTab(tester);
      server
        ..connect(container)
        ..scopes = [joinedList];
      await tester.tap(find.text(shoppingList.lists.headerTitle));
      await tester.pumpAndSettle();
      await receiveInvitation(tester, container);

      await tapText(tester, translations.confirm);

      expectJoinedListShown(container);
      expect(find.text(shoppingList.lists.joinList), findsNothing);
    });
  });

  group('a rejection', () {
    final rejections =
        <
          (
            String description, {
            bool atPreview,
            ResponseBody Function() answer,
            String title,
            String hint,
            bool isRetryable,
          })
        >[
          (
            'of an expired invitation',
            atPreview: true,
            answer: () => problem(410, 'invitation-expired'),
            title: errors.expired.title,
            hint: errors.expired.hint,
            isRetryable: false,
          ),
          (
            'of a withdrawn invitation',
            atPreview: true,
            answer: () => problem(404, 'invitation-not-found'),
            title: errors.invalid.title,
            hint: errors.invalid.hint,
            isRetryable: false,
          ),
          (
            'of an invitation withdrawn since the preview',
            atPreview: false,
            answer: () => problem(404, 'invitation-not-found'),
            title: errors.invalid.title,
            hint: errors.invalid.hint,
            isRetryable: false,
          ),
          (
            'of an invitation for something else than a list',
            atPreview: true,
            answer: () => invitationPreview(kind: 'mealPlan'),
            title: errors.unsupported.title,
            hint: errors.unsupported.hint,
            isRetryable: false,
          ),
          (
            'for a full list',
            atPreview: false,
            answer: () => problem(409, 'scope-full'),
            title: errors.listFull.title,
            hint: errors.listFull.hint,
            isRetryable: true,
          ),
          (
            'for too many shared lists',
            atPreview: false,
            answer: () => problem(409, 'membership-limit-reached'),
            title: errors.tooManySharedLists.title,
            hint: errors.tooManySharedLists.hint,
            isRetryable: true,
          ),
          (
            'for too many requests',
            atPreview: true,
            answer: () => problem(
              429,
              'rate-limited',
              headers: {
                'retry-after': ['90'],
              },
            ),
            title: errors.rateLimited.title,
            hint: errors.rateLimited.hintAfter(duration: '2 Minuten'),
            isRetryable: true,
          ),
          (
            'of a deleted account, which shares its status with an expired '
                'invitation,',
            atPreview: true,
            answer: () => problem(410, 'account-gone'),
            title: errors.failed.title,
            hint: errors.failed.hint,
            isRetryable: true,
          ),
          (
            'by a server error',
            atPreview: false,
            answer: () => ResponseBody.fromString('', 500),
            title: errors.failed.title,
            hint: errors.failed.hint,
            isRetryable: true,
          ),
          (
            'by an unreadable preview',
            atPreview: true,
            answer: () => jsonResponse(['unexpected']),
            title: errors.failed.title,
            hint: errors.failed.hint,
            isRetryable: true,
          ),
          (
            'by an unreadable answer to joining',
            atPreview: false,
            answer: () => jsonResponse({'scopeId': 7}),
            title: errors.failed.title,
            hint: errors.failed.hint,
            isRetryable: true,
          ),
        ];
    for (final rejection in rejections) {
      testWidgets('${rejection.$1} shows its message instead of the error '
          'dialog and ${rejection.isRetryable ? 'offers a retry' : 'ends the '
                    'invitation'}', (tester) async {
        if (rejection.atPreview) {
          server.preview = (_) async => rejection.answer();
        } else {
          server.join = (_) async => rejection.answer();
        }

        final container = await openPreview(tester);
        if (!rejection.atPreview) {
          await tapText(tester, translations.confirm);
        }

        expect(find.text(rejection.title), findsOneWidget);
        expect(find.text(rejection.hint), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        expect(
          find.text(translations.retry),
          rejection.isRetryable ? findsOneWidget : findsNothing,
        );
        expect(
          container.read(pendingInvitationProvider),
          rejection.isRetryable ? isNotNull : isNull,
        );
      });
    }

    testWidgets('leaves no trace of the invitation in the log', (tester) async {
      server.join = (_) async => problem(409, 'scope-full');
      final container = await openPreview(tester);
      await tapText(tester, translations.confirm);

      final log = container
          .read(talkerProvider)
          .history
          .map((entry) => entry.generateTextMessage())
          .join('\n');

      expect(log, contains(joinPath));
      expect(log, isNot(contains(invitationSecret)));
    });
  });

  group('a retry', () {
    testWidgets('after a failed preview loads it again', (tester) async {
      server.preview = (_) async => throw const SocketException('offline');
      await openPreview(tester);
      expect(find.text(errors.unanswered.title), findsOneWidget);

      server.preview = (_) async => invitationPreview();
      await tapText(tester, translations.retry);

      expect(invitationText, findsOneWidget);
    });

    testWidgets('repeats the operation id after no answer and a server error, '
        'and takes a new one after each rejection, also without a type', (
      tester,
    ) async {
      final answers = <Future<ResponseBody> Function()>[
        () async => throw const SocketException('offline'),
        () async => ResponseBody.fromString('', 503),
        () async => problem(409, 'scope-full'),
        () async => ResponseBody.fromString('', 400),
        () async => problem(410, 'invitation-expired'),
      ];
      server.join = (_) => answers.removeAt(0)();
      await openPreview(tester);

      await tapText(tester, translations.confirm);
      for (var retry = 0; retry < 4; retry++) {
        await tapText(tester, translations.retry);
      }

      final ids = server.joinOperationIds;
      expect(ids, hasLength(5));
      expect(ids[1], ids[0]);
      expect(ids[2], ids[0]);
      expect({ids[2], ids[3], ids[4]}, hasLength(3));
    });

    testWidgets('is offered after 60 seconds without an answer and repeats '
        'the operation id', (tester) async {
      server.join = (_) => Completer<ResponseBody>().future;
      await openPreview(tester);
      await tester.tap(find.text(translations.confirm));
      await tester.pump(const Duration(seconds: 59));
      expect(find.text(translations.retry), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      await settleJoining(tester);
      expect(find.text(errors.unanswered.title), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      server.join = (_) async => problem(410, 'invitation-expired');
      await tapText(tester, translations.retry);

      final ids = server.joinOperationIds;
      expect(ids, hasLength(2));
      expect(ids[1], ids[0]);
    });
  });

  group('leaving', () {
    testWidgets('by the button forgets the invitation', (tester) async {
      final container = await openPreview(tester);

      await tapText(tester, translations.cancel);

      expect(pageStackOf(container), [HomeRoute.name]);
      expect(container.read(pendingInvitationProvider), isNull);
    });

    testWidgets('by the system back forgets the invitation', (tester) async {
      final container = await openPreview(tester);

      await tester.binding.handlePopRoute();
      await settleJoining(tester);

      expect(pageStackOf(container), [HomeRoute.name]);
      expect(container.read(pendingInvitationProvider), isNull);
    });

    testWidgets('while joining opens nothing, but fetches the joined list', (
      tester,
    ) async {
      final answer = Completer<ResponseBody>();
      server
        ..join = ((_) => answer.future)
        ..scopes = [listBlock('own', 'Eigene')];
      final container = await pumpHome(tester);
      await runRound(tester, container);
      await receiveInvitation(tester, container);
      await tester.tap(find.text(translations.confirm));
      await pumpBounded(tester);

      server.scopes = [joinedList];
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pump();
      answer.complete(jsonResponse({'scopeId': 'joined'}));
      await settleJoining(tester);

      expect(find.byType(ShoppingListScreen), findsNothing);
      expect(container.read(readyShoppingListsProvider), hasLength(2));
      expect(container.read(openedShoppingListProvider).listId, 'own');
    });
  });

  group('another invitation', () {
    testWidgets('replaces the shown one', (tester) async {
      final container = await openPreview(tester);
      server.preview = (_) async => invitationPreview(listName: 'Party');

      await receiveInvitation(tester, container, otherInvitationLink);

      expect(
        find.text(translations.invitation(owner: 'Anna', list: 'Party')),
        findsOneWidget,
      );
      expect(pageStackOf(container), [HomeRoute.name, JoinListRoute.name]);
    });

    testWidgets('during a running join keeps its preview when the first one '
        'answers', (tester) async {
      final answer = Completer<ResponseBody>();
      server
        ..join = ((_) => answer.future)
        ..scopes = [joinedList];
      final container = await openPreview(tester);
      await tester.tap(find.text(translations.confirm));
      await pumpBounded(tester);
      server.preview = (_) async => invitationPreview(listName: 'Party');
      await receiveInvitation(tester, container, otherInvitationLink);

      answer.complete(jsonResponse({'scopeId': 'joined'}));
      await settleJoining(tester);

      expect(
        find.text(translations.invitation(owner: 'Anna', list: 'Party')),
        findsOneWidget,
      );
      expect(
        container.read(pendingInvitationProvider)?.secret,
        otherInvitationSecret,
      );
      expect(container.read(readyShoppingListsProvider), hasLength(1));
    });

    testWidgets('to the same list keeps waiting when the round of the first '
        'one ends without the list', (tester) async {
      final firstRound = Completer<void>();
      final secondRound = Completer<void>();
      server
        ..preview = ((_) async => invitationPreview(isMember: true))
        ..scopes = [];
      final container = await pumpHome(tester);
      // The scheduler also runs a round of its own when it starts.
      await tester.runAsync(container.read(syncSchedulerProvider).syncNow);
      await settleJoining(tester);
      server.syncGate = firstRound;
      await receiveInvitation(tester, container);
      expect(find.text(translations.joined.loading), findsOneWidget);
      await receiveInvitation(tester, container, otherInvitationLink);
      expect(server.countOf(joinPath), 2);

      server.syncGate = secondRound;
      firstRound.complete();
      await settleJoining(tester);
      expect(find.text(translations.joined.loading), findsOneWidget);
      expect(find.text(translations.joined.delayed), findsNothing);
      server.scopes = [joinedList];
      secondRound.complete();
      await settleJoining(tester);

      expectJoinedListShown(container);
    });

    testWidgets('after an expired one starts over, also with the same link', (
      tester,
    ) async {
      server.preview = (_) async => problem(410, 'invitation-expired');
      final container = await openPreview(tester);
      expect(find.text(errors.expired.title), findsOneWidget);

      server.preview = (_) async => invitationPreview();
      await receiveInvitation(tester, container);

      expect(invitationText, findsOneWidget);
    });
  });

  group('an unknown name', () {
    testWidgets('holds the preview back until a round brings it', (
      tester,
    ) async {
      final container = await pumpHome(tester, profile: null);

      await receiveInvitation(tester, container);
      expect(find.text(errors.unanswered.title), findsOneWidget);
      expect(server.countOf(previewPath), 0);

      await tester.runAsync(() {
        final database = container.read(appDatabaseProvider);
        return database
            .customStatement(
              'INSERT INTO account_profiles '
              '(scope_id, display_name, display_name_confirmed) '
              "VALUES ('personal', 'Berta', 1)",
            )
            .then(
              (_) => database.markTablesUpdated([database.accountProfiles]),
            );
      });
      await settleJoining(tester);

      expect(invitationText, findsOneWidget);
    });

    testWidgets('is fetched by the round that the page starts', (tester) async {
      server.scopes = [
        scopeBlock(
          personalScopeId,
          fullState: true,
          records: [accountProfileRecord(confirmedProfile)],
        ),
      ];
      final container = await pumpHome(tester, profile: null);
      container
          .read(pendingInvitationProvider.notifier)
          .receive(invitationLink);
      final states = <JoinListState>[];
      container.listen(joinListProvider, (_, state) => states.add(state));

      await settleJoining(tester);

      expect(invitationText, findsOneWidget);
      expect(states, isNot(contains(isA<JoinListFailed>())));
    });
  });
}
