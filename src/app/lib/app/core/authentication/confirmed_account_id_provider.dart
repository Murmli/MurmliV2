import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../api/api_client_provider.dart';
import '../api/problems/api_failure.dart';
import '../api/requests/api_request_result.dart';
import '../api/requests/send_api_request.dart';
import '../lifecycle/app_foreground_provider.dart';
import '../network/network_available_provider.dart';
import '../time/clock_provider.dart';
import '../time/server_wait.dart';
import 'account.dart';
import 'signed_in_account_provider.dart';

part 'confirmed_account_id_provider.g.dart';

/// The id of the signed-in account once the API has named it in this process,
/// `null` until then.
@Riverpod(keepAlive: true)
class ConfirmedAccountId extends _$ConfirmedAccountId {
  Account? _unconfirmedAccount;
  Future<void>? _runningRequest;
  late ServerWait _serverWait;

  @override
  String? build() {
    final account = ref.watch(signedInAccountProvider);
    _unconfirmedAccount = null;
    _runningRequest = null;
    _serverWait = ServerWait(ref.watch(appClockProvider));
    ref
      ..listen(appForegroundProvider, (_, isForeground) {
        if (isForeground) {
          unawaited(retry());
        }
      })
      ..listen(networkAvailableProvider, (previous, isAvailable) {
        if (previous == false && isAvailable) {
          unawaited(retry());
        }
      });
    if (account == null || account.isConfirmed) {
      return account?.id;
    }
    _unconfirmedAccount = account;
    unawaited(retry());
    return null;
  }

  /// Completes when the running request, or the one this call starts, has
  /// ended with any result, and at once when there is nothing to ask for or
  /// the server still wants the app to wait. Never throws.
  Future<void> retry() {
    final account = _unconfirmedAccount;
    if (account == null || _serverWait.remaining() != null) {
      return Future.value();
    }
    return _runningRequest ??= _confirm(account);
  }

  Future<void> _confirm(Account account) async {
    final result = await sendApiRequest(
      ref.read(apiClientProvider),
      '/v1/users/me',
      method: 'GET',
    );
    if (!ref.mounted ||
        !identical(ref.read(signedInAccountProvider), account)) {
      return;
    }
    _runningRequest = null;
    switch (result) {
      case ApiAnswered(body: {'id': final String id}):
        // The endpoint may create a new account when the stored one is gone,
        // so a different id is no confirmation, and asking again is pointless.
        _unconfirmedAccount = null;
        if (id == account.id) {
          state = id;
        }
      case ApiRequestFailed(failure: ApiRejection(:final retryAfter?)):
        _serverWait.start(retryAfter);
      case ApiAnswered() || ApiRequestFailed():
    }
  }
}
