import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/start_app.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/authentication.dart';
import '../helpers/fakes/purchases_gateway.dart';
import '../helpers/preferences.dart';
import '../helpers/provider_container.dart';
import '../helpers/pump/pump_app.dart';
import '../helpers/shopping_list/invitations.dart';
import '../helpers/shopping_list/shopping_list_tab.dart';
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
}
