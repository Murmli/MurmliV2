import 'dart:async';

import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/authentication/confirmed_account_id_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/network/network_available_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/http_client_adapter.dart';
import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';

void main() {
  late ProviderContainer container;
  late RecordingHttpClientAdapter api;
  late DateTime now;
  late Future<ResponseBody> Function(RequestOptions request) answer;

  setUp(() {
    now = DateTime.utc(2026, 11, 22, 12);
    answer = respondAsApi;
  });

  Future<void> start({
    bool networkAvailable = true,
    Map<String, String> secureStorage = const {},
  }) async {
    container = createContainer(
      await createPreferences({PreferenceKeys.installed: true}),
      clock: Clock(() => now),
      networkAvailable: networkAvailable,
      secureStorage: {...secureStorage},
      overrides: [
        appForegroundProvider.overrideWithBuild((ref, notifier) => true),
      ],
    );
    api = recordAuthenticationRequests(
      container,
      respondFromAuth: (request) async => request.uri.path == tokenPath
          ? jsonResponse({'token': jsonWebTokenIssuedAt(now)})
          : await respondAsAuth(request),
      respondFromApi: (request) => answer(request),
    ).api;
    container.listen(confirmedAccountIdProvider, (_, _) {});
  }

  Future<void> startRestored({bool networkAvailable = true}) async {
    await start(
      networkAvailable: networkAvailable,
      secureStorage: storedSession(accountId),
    );
    await container.read(signedInAccountProvider.notifier).restore();
    await pumpEventQueue();
  }

  String? confirmedId() => container.read(confirmedAccountIdProvider);

  Future<void> retry() =>
      container.read(confirmedAccountIdProvider.notifier).retry();

  Future<void> signInAgain() => container
      .read(signedInAccountProvider.notifier)
      .signInWithEmail(email: signInEmail, password: signInPassword);

  Future<void> signOut() =>
      container.read(signedInAccountProvider.notifier).signOut();

  Future<void> returnToForeground() async {
    container.read(appForegroundProvider.notifier).state = false;
    await pumpEventQueue();
    container.read(appForegroundProvider.notifier).state = true;
    await pumpEventQueue();
  }

  Future<void> setNetwork({required bool isAvailable}) async {
    container.read(networkAvailableProvider.notifier).state = isAvailable;
    await pumpEventQueue();
  }

  Future<ResponseBody> withoutNetwork(RequestOptions request) async =>
      throw DioException.connectionError(
        requestOptions: request,
        reason: 'no network',
      );

  test('a restored session has a confirmed id only once the API answered with '
      'it, and occasions afterwards send nothing', () async {
    final pending = Completer<ResponseBody>();
    answer = (_) => pending.future;
    await startRestored();

    expect(confirmedId(), isNull);
    final request = api.requests.single;
    expect((request.method, request.uri.path), ('GET', '/v1/users/me'));

    pending.complete(jsonResponse({'id': accountId}));
    await pumpEventQueue();
    expect(confirmedId(), accountId);

    await returnToForeground();
    await retry();
    expect(api.requests, hasLength(1));
    expect(confirmedId(), accountId);
  });

  test('a different id in the answer confirms nothing and is never asked for '
      'again', () async {
    answer = (_) async => jsonResponse({'id': 'new-account'});
    await startRestored();
    answer = respondAsApi;

    await returnToForeground();
    await setNetwork(isAvailable: false);
    await setNetwork(isAvailable: true);
    await retry();

    expect(confirmedId(), isNull);
    expect(api.requests, hasLength(1));
  });

  test('a start without a network confirms the id after the network returns '
      'and opens no error dialog', () async {
    answer = withoutNetwork;
    await startRestored(networkAvailable: false);
    expect(confirmedId(), isNull);
    expect(api.requests, hasLength(1));

    answer = respondAsApi;
    await setNetwork(isAvailable: true);

    expect(confirmedId(), accountId);
    expect(container.read(failedApiRequestTraceIdProvider), isNull);
  });

  test('an answer without an id is asked for again on the return to the '
      'foreground', () async {
    answer = (_) async => jsonResponse(<String, Object?>{});
    await startRestored();
    expect(confirmedId(), isNull);

    answer = respondAsApi;
    await returnToForeground();

    expect(confirmedId(), accountId);
  });

  test('a sign-in confirms the id at once without a further request and a '
      'sign-out removes it', () async {
    await start();

    await signInAgain();
    expect(confirmedId(), accountId);
    await pumpEventQueue();
    expect(api.requests, hasLength(1));

    await signOut();
    expect(confirmedId(), isNull);
    await retry();
    expect(api.requests, hasLength(1));
  });

  test('an answer that arrives after a change of the account does not '
      'count', () async {
    final late = Completer<ResponseBody>();
    answer = (_) => late.future;
    await startRestored();
    await signOut();
    answer = (_) async => jsonResponse({'id': 'other-account'});
    await signInAgain();

    late.complete(jsonResponse({'id': accountId}));
    await pumpEventQueue();

    expect(confirmedId(), 'other-account');
  });

  test('occasions within the wait that the server asked for send nothing, the '
      'first one after it does', () async {
    answer = (_) async => jsonResponse(
      {'type': '${apiProblemTypePrefix}rate-limited'},
      statusCode: 429,
      headers: {
        'retry-after': ['60'],
      },
    );
    await startRestored();
    answer = respondAsApi;

    now = now.add(const Duration(seconds: 59));
    await returnToForeground();
    await setNetwork(isAvailable: false);
    await setNetwork(isAvailable: true);
    await retry();
    expect(api.requests, hasLength(1));

    now = now.add(const Duration(seconds: 1));
    await retry();
    expect(api.requests, hasLength(2));
    expect(confirmedId(), accountId);
  });

  test('retry during a request waits for that one, and after its failure '
      'starts the next', () async {
    final answers = [Completer<ResponseBody>(), Completer<ResponseBody>()];
    answer = (_) => answers[api.requests.length - 1].future;
    await startRestored();
    var completed = 0;
    unawaited(retry().then((_) => completed++));
    unawaited(retry().then((_) => completed++));
    await returnToForeground();
    expect((api.requests.length, completed), (1, 0));

    answers.first.complete(ResponseBody.fromString('', 503));
    await pumpEventQueue();
    expect((api.requests.length, completed), (1, 2));
    expect(confirmedId(), isNull);

    unawaited(retry().then((_) => completed++));
    await pumpEventQueue();
    expect((api.requests.length, completed), (2, 2));

    answers.last.complete(jsonResponse({'id': accountId}));
    await pumpEventQueue();
    expect(completed, 3);
    expect(confirmedId(), accountId);
  });

  test('the log names neither the stored nor a different id', () async {
    answer = (_) async => jsonResponse({'id': 'new-account'});
    await startRestored();

    final log = [
      for (final entry in container.read(talkerProvider).history)
        '${entry.generateTextMessage()} ${entry.exception} ${entry.error}',
    ].join('\n');
    expect(log, contains('/v1/users/me 200'));
    expect(log, isNot(contains(accountId)));
    expect(log, isNot(contains('new-account')));
  });
}
