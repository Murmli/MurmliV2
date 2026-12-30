import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/credits/models/credit_snapshot.dart';
import 'package:app/app/features/credits/models/credits.dart';
import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';

typedef Answer = Future<ResponseBody> Function(RequestOptions request);

/// Like a real device without a network.
Future<ResponseBody> withoutNetwork(RequestOptions request) async =>
    throw DioException.connectionError(
      requestOptions: request,
      reason: 'no network',
    );

Future<ResponseBody> unavailable(RequestOptions request) async =>
    ResponseBody.fromString('', 503);

Map<String, Object?> creditsBody({required int balance}) => {
  'balance': balance,
  'origin': 'own',
  'lots': const <Object?>[],
  'period': null,
  'prices': const <Object?>[],
};

CreditsAvailable availableCredits({
  required int balance,
  bool mayBeOutdated = false,
}) => CreditsAvailable(
  CreditSnapshot(
    credits: Credits(
      balance: balance,
      origin: CreditsOrigin.own,
      lots: const [],
      period: null,
      prices: const [],
    ),
    fetchedAt: DateTime.utc(2026, 5, 6, 12),
  ),
  mayBeOutdated: mayBeOutdated,
);

/// An app with the database of the device, a scripted answer for one path and
/// a sync core that binds the local data to the account.
class CreditsTestApp {
  CreditsTestApp(this.path);

  final String path;
  DateTime now = DateTime.utc(2026, 5, 6, 12);
  Answer answer = unavailable;
  final requests = <RequestOptions>[];
  late AppDatabase database;
  late ProviderContainer container;

  Future<void> setUp() async {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    await start();
  }

  /// A second call restarts the app on the same device.
  Future<void> start({bool networkAvailable = true}) async {
    container = createContainer(
      await createPreferences(),
      database: database,
      clock: Clock(() => now),
      networkAvailable: networkAvailable,
      overrides: [
        appForegroundProvider.overrideWithBuild((ref, notifier) => true),
      ],
    );
  }

  Future<void> signInAs(String id) async {
    recordAuthenticationRequests(
      container,
      respondFromApi: (request) async {
        if (request.uri.path != path) {
          return jsonResponse({'id': id});
        }
        requests.add(request);
        return answer(request);
      },
    );
    await container
        .read(signedInAccountProvider.notifier)
        .signInWithEmail(email: signInEmail, password: signInPassword);
    container.read(syncCoreProvider);
    await settle();
  }

  Future<void> signOut() async {
    await container.read(signedInAccountProvider.notifier).signOut();
    await settle();
  }

  Future<void> returnToForeground() async {
    container.read(appForegroundProvider.notifier).state = false;
    await settle();
    container.read(appForegroundProvider.notifier).state = true;
    await settle();
  }

  Future<void> setNetwork({required bool isAvailable}) async {
    container.read(networkAvailableProvider.notifier).state = isAvailable;
    await settle();
  }

  Future<void> settle() => pumpEventQueue(times: 200);
}
