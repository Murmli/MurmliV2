import 'package:app/app/app.dart';
import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/purchases/sdk/purchases_gateway.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/sync/status/sync_activity_provider.dart';
import 'package:app/app/core/sync/sync_activity.dart';
import 'package:app/app/features/settings/providers/app_language_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/incoming_invitation_links_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../account_profiles.dart';
import '../authentication.dart';
import '../preferences.dart';
import '../provider_container.dart';

const pumpedAppVersion = '1.2.3';
const pumpedBuildNumber = '45';

Future<ProviderContainer> pumpApp(
  WidgetTester tester, {
  Map<String, Object> storedPreferences = const {},
  Flavor? flavor,
  bool? debugBuild,
  Account? signedInAccount,
  AppDatabase? database,
  PurchasesGateway? purchasesGateway,
  bool firstSyncCompleted = true,
  bool networkAvailable = true,
  Stream<String>? incomingLinks,
  AccountProfile? profile = confirmedProfile,
  List<Override> overrides = const [],
  Clock? clock,
  Future<ResponseBody> Function(RequestOptions request) respondFromAuth =
      respondAsAuth,
  Future<ResponseBody> Function(RequestOptions request) respondFromApi =
      respondAsApi,
}) async {
  tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  PackageInfo.setMockInitialValues(
    appName: 'Murmli',
    packageName: 'app',
    version: pumpedAppVersion,
    buildNumber: pumpedBuildNumber,
    buildSignature: '',
  );

  final container = createContainer(
    await createPreferences({
      PreferenceKeys.installed: true,
      ...storedPreferences,
    }),
    flavor: flavor,
    debugBuild: debugBuild,
    clock: clock,
    database: database,
    purchasesGateway: purchasesGateway,
    networkAvailable: networkAvailable,
    incomingLinks: incomingLinks,
    overrides: [
      // The real one would start the scheduler and with it timers.
      currentSyncActivityProvider.overrideWithBuild(
        (ref, notifier) => SyncActivity.idle,
      ),
      ...overrides,
    ],
    secureStorage: {
      if (signedInAccount != null) ...storedSession(signedInAccount.id),
    },
  );
  // production has no auth address, signed-out tests make no auth requests.
  if (signedInAccount != null) {
    recordAuthenticationRequests(
      container,
      respondFromAuth: respondFromAuth,
      respondFromApi: respondFromApi,
    );
    if (firstSyncCompleted) {
      await completeFirstSync(
        tester,
        container,
        signedInAccount,
        profile: profile,
      );
    }
  }
  await container.read(signedInAccountProvider.notifier).restore();
  if (incomingLinks != null) {
    container.read(incomingInvitationLinksProvider);
  }
  // Loading the deferred translations of a stored non-base language ends with
  // a timer, which the fake clock of the test zone fires only on a pump.
  await tester.runAsync(container.read(selectedAppLanguageProvider).apply);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TranslationProvider(child: const MurmliApp()),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Stores the state after the first completed sync of [account] with its
/// personal scope and [profile], so the sync core accepts writes without a
/// round against a server.
Future<void> completeFirstSync(
  WidgetTester tester,
  ProviderContainer container,
  Account account, {
  AccountProfile? profile = confirmedProfile,
}) => tester.runAsync(() {
  final database = container.read(appDatabaseProvider);
  // One transaction like the first sync: a second write in the same runAsync
  // would wait for the queries it triggers in the fake zone.
  return database.transaction(() async {
    await database
        .into(database.syncStates)
        .insertOnConflictUpdate(
          SyncStatesCompanion.insert(
            id: const Value(1),
            accountId: Value(account.id),
            firstSyncCompleted: const Value(true),
          ),
        );
    await database
        .into(database.syncScopes)
        .insert(
          SyncScopesCompanion.insert(scopeId: 'personal', kind: 'personal'),
        );
    if (profile != null) {
      await database
          .into(database.accountProfiles)
          .insert(
            AccountProfilesCompanion.insert(
              scopeId: 'personal',
              displayName: profile.displayName,
              displayNameConfirmed: profile.displayNameConfirmed,
            ),
          );
    }
  });
});
