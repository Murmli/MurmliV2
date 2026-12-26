import 'dart:async';
import 'dart:io';

import 'package:app/app/core/account_profile/account_profile.dart';
import 'package:app/app/core/account_profile/account_profile_data_type.dart';
import 'package:app/app/core/account_profile/display_name_change_result.dart';
import 'package:app/app/core/account_profile/known_account_profile_provider.dart';
import 'package:app/app/core/api/api_client_provider.dart';
import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/sync/sync_scheduler.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/authentication.dart';
import '../../../helpers/fakes/http_client_adapter.dart';
import '../sync/sync_test_setup.dart';

const _random = AccountProfile(
  displayName: 'Murmli 1',
  displayNameConfirmed: false,
);
const _anna = AccountProfile(displayName: 'Anna', displayNameConfirmed: true);
const _bea = AccountProfile(displayName: 'Bea', displayNameConfirmed: true);

Map<String, Object?> _userWith(AccountProfile profile) => {
  'id': accountId,
  'displayName': profile.displayName,
  'displayNameConfirmed': profile.displayNameConfirmed,
};

ResponseBody _problem(
  int status,
  String? code, [
  Map<String, Object?> fields = const {},
]) => jsonResponse({
  'type': ?(code == null ? null : '$apiProblemTypePrefix$code'),
  ...fields,
}, statusCode: status);

Map<String, Object?> _recordOf(AccountProfile profile) => {
  'dataType': 'accountProfile',
  'id': personalScopeId,
  'fields': {
    'displayName': profile.displayName,
    'displayNameConfirmed': profile.displayNameConfirmed,
  },
};

void main() {
  late SyncTestHarness harness;
  late RecordingHttpClientAdapter api;
  late Future<ResponseBody> Function() answerChange;

  setUp(() async {
    harness = await SyncTestHarness.start(
      dataTypes: const [AccountProfileDataType()],
    );
    api = RecordingHttpClientAdapter(
      respond: (request) => request.uri.path == '/v1/users/me/display-name'
          ? answerChange()
          : harness.server.adapter.respond(request),
    );
    harness.container.read(apiClientProvider).httpClientAdapter = api;
    harness.container.listen(knownAccountProfileProvider, (_, _) {});
  });

  Future<AccountProfile?> readKnown() async {
    await pumpEventQueue();
    return harness.container.read(knownAccountProfileProvider);
  }

  Future<DisplayNameChangeResult> change(String name) => harness.container
      .read(knownAccountProfileProvider.notifier)
      .changeDisplayName(name);

  Map<String, Object?> laterRound(AccountProfile profile) => harness.response(
    token: 'later-token',
    scopes: [
      scopeBlock(personalScopeId, records: [_recordOf(profile)]),
    ],
  );

  Future<void> completeLaterRound(AccountProfile profile) async {
    harness.server.answer((_) => laterRound(profile));
    expect(await harness.core.runRound(), roundOutcome);
  }

  Future<SignInResult> signInAgain(Map<String, Object?> user) async {
    final account = harness.container.read(signedInAccountProvider.notifier);
    await account.signOut();
    recordAuthenticationRequests(
      harness.container,
      respondFromApi: (_) async => jsonResponse(user),
    );
    final result = await account.signInWithEmail(
      email: signInEmail,
      password: signInPassword,
    );
    harness.container.read(apiClientProvider).httpClientAdapter = api;
    return result;
  }

  group('KnownAccountProfile', () {
    test(
      'sign-in with a profile in the answer knows it before any round',
      () async {
        await signInAgain(_userWith(_random));

        expect(harness.container.read(knownAccountProfileProvider), _random);
        expect(await readKnown(), _random);
      },
    );

    for (final (description, user) in <(String, Map<String, Object?>)>[
      ('without the fields', {'id': accountId}),
      (
        'with a name of the wrong type',
        {'id': accountId, 'displayName': 1, 'displayNameConfirmed': false},
      ),
      (
        'with a confirmation of the wrong type',
        {'id': accountId, 'displayName': 'Anna', 'displayNameConfirmed': 'no'},
      ),
    ]) {
      test('sign-in $description succeeds with an unknown profile', () async {
        expect(await signInAgain(user), SignInResult.signedIn);

        expect(await readKnown(), isNull);
      });
    }

    test('the answer of the sign-in wins over the profile stored earlier until '
        'a round changes that', () async {
      await harness.completeFirstRound(records: [_recordOf(_random)]);
      expect(await readKnown(), _random);

      await signInAgain(_userWith(_anna));
      expect(await readKnown(), _anna);

      await completeLaterRound(_bea);
      expect(await readKnown(), _bea);
    });

    test(
      'changing the name sends it, takes the answer over and runs a round',
      () async {
        await harness.completeFirstRound(records: [_recordOf(_random)]);
        answerChange = () async => jsonResponse(_userWith(_anna));

        expect(await change('Anna '), const DisplayNameChanged());

        final request = api.requests.last;
        expect(request.method, 'PUT');
        expect(request.uri.path, '/v1/users/me/display-name');
        expect(request.data, {'displayName': 'Anna '});
        expect(await readKnown(), _anna);
        expect(api.requests.last.uri.path, '/v1/sync');
      },
    );

    test('an older round that finishes after the confirmation does not bring '
        'the unconfirmed name back', () async {
      await signInAgain(_userWith(_random));
      final olderRound = harness.server.answerAfterRelease(
        (_) => harness.response(
          token: firstToken,
          coversAllScopes: true,
          scopes: [
            scopeBlock(
              personalScopeId,
              fullState: true,
              records: [_recordOf(_random)],
            ),
          ],
        ),
      );
      final outcome = harness.core.runRound();
      await olderRound.arrived;
      answerChange = () async => jsonResponse(_userWith(_anna));
      await change('Anna');

      olderRound.release();
      expect(await outcome, roundOutcome);

      expect(await readKnown(), _anna);
    });

    test('a name changed on another device replaces the held answer', () async {
      await harness.completeFirstRound(records: [_recordOf(_random)]);
      answerChange = () async => jsonResponse(_userWith(_anna));
      await change('Anna');
      expect(await readKnown(), _anna);

      harness.server.answer((_) => laterRound(_bea));
      await harness.container.read(syncSchedulerProvider).syncNow();

      expect(await readKnown(), _bea);
    });

    test('the end of the session clears the held answer', () async {
      await signInAgain(_userWith(_anna));

      await harness.container.read(signedInAccountProvider.notifier).signOut();

      expect(await readKnown(), isNull);
    });

    for (final (reason, expected) in [
      ('empty', DisplayNameInvalidReason.empty),
      ('tooLong', DisplayNameInvalidReason.tooLong),
      ('invalidCharacters', DisplayNameInvalidReason.invalidCharacters),
      ('offensive', DisplayNameInvalidReason.offensive),
      ('somethingNew', DisplayNameInvalidReason.unknown),
      (null, DisplayNameInvalidReason.unknown),
    ]) {
      test('a name rejected with the reason $reason is invalid', () async {
        answerChange = () async =>
            _problem(400, 'display-name-invalid', {'reason': ?reason});

        expect(await change('Anna'), DisplayNameInvalid(expected));
        expect(await readKnown(), isNull);
      });
    }

    test(
      'the reached limit of the day carries the next possible time',
      () async {
        final nextChangeAt = DateTime.utc(2026, 11, 27);
        answerChange = () async => _problem(
          409,
          'display-name-change-limit-reached',
          {'nextChangeAt': nextChangeAt.millisecondsSinceEpoch},
        );

        expect(
          await change('Anna'),
          DisplayNameChangeLimitReached(nextChangeAt: nextChangeAt),
        );
      },
    );

    test('without an answer the change is unanswered and no error dialog is '
        'reported', () async {
      answerChange = () async => throw const SocketException('offline');

      expect(await change('Anna'), const DisplayNameChangeUnanswered());
      expect(harness.container.read(failedApiRequestTraceIdProvider), isNull);
    });

    for (final (description, status, code) in [
      ('a deleted account', 410, 'account-gone'),
      ('a disturbed database', 503, 'service-unavailable'),
      ('a gateway without a problem', 502, null),
    ]) {
      test('$description fails the change', () async {
        answerChange = () async => _problem(status, code);

        expect(await change('Anna'), const DisplayNameChangeFailed());
      });
    }

    test('an unreadable success fails the change', () async {
      answerChange = () async => jsonResponse({'id': accountId});

      expect(await change('Anna'), const DisplayNameChangeFailed());
    });

    test('a session that has ended fails the change instead of naming the '
        'network', () async {
      await harness.container.read(signedInAccountProvider.notifier).signOut();

      expect(await change('Anna'), const DisplayNameChangeFailed());
    });

    test('an answer that arrives after signing out is dropped', () async {
      final answer = Completer<ResponseBody>();
      answerChange = () => answer.future;
      final result = change('Anna');
      await pumpEventQueue();
      expect(api.requests, hasLength(1));
      await harness.container.read(signedInAccountProvider.notifier).signOut();

      answer.complete(jsonResponse(_userWith(_anna)));

      expect(await result, const DisplayNameChangeFailed());
      expect(await readKnown(), isNull);
    });
  });
}
