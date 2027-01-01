import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/start_app.dart';
import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/account_statuses.dart';
import '../helpers/authentication.dart';
import '../helpers/fakes/purchases_gateway.dart';
import '../helpers/preferences.dart';
import '../helpers/provider_container.dart';
import '../helpers/pump/pump_app.dart';
import '../helpers/shopping_list/invitations.dart';
import '../helpers/shopping_list/shopping_list_tab.dart';
import 'core/sync/sync_test_setup.dart';
import 'features/credits/credits_test_setup.dart';
import 'features/shopping_list/data/items/drift_shopping_item_repository_test.dart'
    show listId, serverItem;
import 'features/shopping_list/data/lists/drift_shopping_list_repository_test.dart'
    show listBlock;

void main() {
  testWidgets('an item refined after the app start fetches the credits once', (
    tester,
  ) async {
    final server = FakeInvitationServer();
    void serveItem({required bool isRaw}) => server.scopes = [
      listBlock(
        listId,
        'Wocheneinkauf',
        items: [serverItem('item', aiPending: isRaw)],
      ),
    ];
    final container = createContainer(
      await createPreferences({PreferenceKeys.installed: true}),
      clock: Clock(tester.binding.clock.now),
      secureStorage: storedSession(shoppingListTestAccount.id),
      incomingLinks: const Stream.empty(),
      overrides: [inBackground],
    );
    var creditRequestCount = 0;
    recordAuthenticationRequests(
      container,
      respondFromApi: (request) async {
        if (request.method == 'GET' && request.uri.path == '/v1/credits') {
          creditRequestCount++;
          return jsonResponse(creditsBody(balance: 12));
        }
        return server.respond(request);
      },
    );
    await completeFirstSync(tester, container, shoppingListTestAccount);
    serveItem(isRaw: true);
    final started = startApp(container);
    await settleJoining(tester);
    await started;
    creditRequestCount = 0;

    serveItem(isRaw: false);
    await tester.runAsync(container.read(syncCoreProvider).runRound);
    await settleJoining(tester);

    expect(creditRequestCount, 1);
  });

  testWidgets('the purchases SDK follows the account from the app start on '
      'without any widget that shows it', (tester) async {
    final gateway = FakePurchasesGateway();
    final container = createContainer(
      await createPreferences({PreferenceKeys.installed: true}),
      clock: Clock(tester.binding.clock.now),
      secureStorage: storedSession(shoppingListTestAccount.id),
      incomingLinks: const Stream.empty(),
      purchasesGateway: gateway,
      overrides: [inBackground],
    );
    final server = FakeInvitationServer();
    recordAuthenticationRequests(
      container,
      respondFromApi: (request) async =>
          request.method == 'GET' && request.uri.path == '/v1/users/me'
          ? jsonResponse({'id': shoppingListTestAccount.id})
          : await server.respond(request),
    );
    await completeFirstSync(tester, container, shoppingListTestAccount);
    final started = startApp(container);
    await settleJoining(tester);
    await started;
    expect(gateway.customerId, shoppingListTestAccount.id);
    expect(gateway.anonymous, isFalse);

    await tester.runAsync(
      container.read(signedInAccountProvider.notifier).signOutOfGoneAccount,
    );
    await settleJoining(tester);

    expect(gateway.anonymous, isTrue);
  });

  testWidgets('an open purchase report is sent from the app start on and '
      'fetches the credits once confirmed', (tester) async {
    final database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final container = createContainer(
      await createPreferences({PreferenceKeys.installed: true}),
      clock: Clock(tester.binding.clock.now),
      secureStorage: storedSession(shoppingListTestAccount.id),
      incomingLinks: const Stream.empty(),
      database: database,
      overrides: [inBackground],
    );
    final server = FakeInvitationServer()
      ..scopes = [
        scopeBlock(
          personalScopeId,
          fullState: true,
          records: [accountStatusRecord(subscriptionStatus)],
        ),
      ];
    final requests = <String>[];
    recordAuthenticationRequests(
      container,
      respondFromApi: (request) async {
        requests.add('${request.method} ${request.uri.path}');
        return switch (request.uri.path) {
          '/v1/users/me/purchases' => jsonResponse({
            'subscriptionChanged': true,
          }),
          '/v1/credits' => jsonResponse(creditsBody(balance: 12)),
          _ => await server.respond(request),
        };
      },
    );
    await completeFirstSync(tester, container, shoppingListTestAccount);
    await tester.runAsync(
      () => database
          .into(database.purchaseReports)
          .insert(
            PurchaseReportsCompanion.insert(
              awaitsConfirmation: true,
              takesLonger: false,
            ),
          ),
    );
    final started = startApp(container);
    await settleJoining(tester);
    await started;
    await settleJoining(tester);

    expect(
      container.read(purchaseReporterProvider),
      PurchaseReportProgress.none,
    );
    expect(
      requests,
      containsAllInOrder(['POST /v1/users/me/purchases', 'GET /v1/credits']),
    );
  });

  testWidgets('the rights of the account are known from the app start on '
      'without any widget that shows them', (tester) async {
    final container = createContainer(
      await createPreferences({PreferenceKeys.installed: true}),
      clock: Clock(tester.binding.clock.now),
      secureStorage: storedSession(shoppingListTestAccount.id),
      incomingLinks: const Stream.empty(),
      overrides: [inBackground],
    );
    final server = FakeInvitationServer()
      ..scopes = [
        scopeBlock(
          personalScopeId,
          fullState: true,
          records: [accountStatusRecord(readOnlyStatus)],
        ),
      ];
    recordAuthenticationRequests(container, respondFromApi: server.respond);
    await completeFirstSync(tester, container, shoppingListTestAccount);
    final started = startApp(container);
    await settleJoining(tester);
    await started;

    expect(container.read(accountRightsProvider).mayWrite, isFalse);
  });
}
