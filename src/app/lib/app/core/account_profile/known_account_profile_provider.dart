import 'dart:async';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../api/api_client_provider.dart';
import '../api/problems/api_failure.dart';
import '../api/problems/api_failure_reader.dart';
import '../authentication/account.dart';
import '../authentication/signed_in_account_provider.dart';
import '../sync/sync_scheduler.dart';
import 'account_profile.dart';
import 'account_profile_provider.dart';
import 'display_name_change_result.dart';

part 'known_account_profile_provider.g.dart';

/// An answer of the server, from the sign-in or from [changeDisplayName], is
/// newer than the stored profile and counts until a sync round changes that.
@Riverpod(keepAlive: true)
class KnownAccountProfile extends _$KnownAccountProfile {
  AccountProfile? _answer;

  /// `null` while the stored profile has not been read since the answer.
  ({AccountProfile? profile})? _storedAtAnswer;

  Future<void> _previousChange = Future.value();

  @override
  AccountProfile? build() {
    _answer = ref.watch(signedInAccountProvider)?.profileAtSignIn;
    _storedAtAnswer = null;
    _previousChange = Future.value();
    final stored = ref.listen(
      accountProfileProvider,
      (_, stored) => state = _newestOf(stored),
    );
    return _newestOf(stored.read());
  }

  /// Also confirms the name when it is unchanged.
  ///
  /// Waits for the previous change: the server may handle overlapping requests
  /// in any order, so their answers would not tell which name it kept.
  Future<DisplayNameChangeResult> changeDisplayName(String displayName) async {
    final account = ref.read(signedInAccountProvider);
    final previousChange = _previousChange;
    final change = Completer<void>();
    _previousChange = change.future;
    try {
      await previousChange;
      return identical(ref.read(signedInAccountProvider), account)
          ? await _sendChange(displayName, account)
          : const DisplayNameChangeFailed();
    } finally {
      change.complete();
    }
  }

  Future<DisplayNameChangeResult> _sendChange(
    String displayName,
    Account? account,
  ) async {
    final Response<Object?> response;
    try {
      response = await ref
          .read(apiClientProvider)
          .put<Object?>(
            '/v1/users/me/display-name',
            data: {'displayName': displayName},
            options: Options(extra: {unreportedFailureKey: true}),
          );
    } on DioException catch (error) {
      return _failureOf(error);
    }
    final profile = accountProfileOf(response.data);
    if (profile == null ||
        !identical(ref.read(signedInAccountProvider), account)) {
      return const DisplayNameChangeFailed();
    }
    _takeOver(profile);
    unawaited(ref.read(syncSchedulerProvider).syncNow());
    return const DisplayNameChanged();
  }

  void _takeOver(AccountProfile answer) {
    _answer = answer;
    _storedAtAnswer = null;
    state = _newestOf(ref.read(accountProfileProvider));
  }

  AccountProfile? _newestOf(AsyncValue<AccountProfile?> stored) {
    final answer = _answer;
    // While reloading, the value may still belong to the previous account.
    if (stored is! AsyncData<AccountProfile?>) {
      return answer;
    }
    final profile = stored.value;
    if (answer == null) {
      return profile;
    }
    final storedAtAnswer = _storedAtAnswer ??= (profile: profile);
    // The server never takes a confirmation back, so an unconfirmed profile
    // comes from a round that started before the confirmation.
    final isOlderThanAnswer =
        profile == null ||
        profile == storedAtAnswer.profile ||
        (answer.displayNameConfirmed && !profile.displayNameConfirmed);
    if (isOlderThanAnswer) {
      return answer;
    }
    _answer = null;
    return profile;
  }
}

DisplayNameChangeResult _failureOf(DioException error) {
  // The request was cancelled because the session has ended.
  if (error.type == DioExceptionType.cancel) {
    return const DisplayNameChangeFailed();
  }
  return switch (readApiFailure(error)) {
    ApiRejection(type: 'display-name-invalid', :final reason) =>
      DisplayNameInvalid(
        DisplayNameInvalidReason.values.asNameMap()[reason] ??
            DisplayNameInvalidReason.unknown,
      ),
    ApiRejection(
      type: 'display-name-change-limit-reached',
      :final nextChangeAt?,
    ) =>
      DisplayNameChangeLimitReached(
        nextChangeAt: DateTime.fromMillisecondsSinceEpoch(
          nextChangeAt,
          isUtc: true,
        ),
      ),
    ApiUnanswered() => const DisplayNameChangeUnanswered(),
    ApiRejection() ||
    ApiUnexpectedResponse() => const DisplayNameChangeFailed(),
  };
}
