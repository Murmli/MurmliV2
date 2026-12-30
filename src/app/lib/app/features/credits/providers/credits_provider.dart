import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_client_provider.dart';
import '../../../core/api/requests/api_request_result.dart';
import '../../../core/api/requests/send_api_request.dart';
import '../../../core/authentication/account.dart';
import '../../../core/authentication/signed_in_account_provider.dart';
import '../../../core/concurrency/serial_queue.dart';
import '../../../core/lifecycle/app_foreground_provider.dart';
import '../../../core/network/network_available_provider.dart';
import '../../../core/time/clock_provider.dart';
import '../data/credits_failure_reader.dart';
import '../data/credits_reader.dart';
import '../models/credit_snapshot.dart';
import '../models/credits_state.dart';
import 'credit_snapshot_store_provider.dart';

part 'credits_provider.g.dart';

/// The credits of the signed-in account for the whole app. Failures are part
/// of the state, because Riverpod would repeat a provider that throws.
@Riverpod(keepAlive: true)
class CurrentCredits extends _$CurrentCredits {
  Account? _account;
  var _requests = SerialQueue();
  Future<void>? _waitingRefresh;

  @override
  CreditsState build() {
    final account = _account = ref.watch(signedInAccountProvider);
    _requests = SerialQueue();
    _waitingRefresh = null;
    ref
      ..listen(appForegroundProvider, (_, isForeground) {
        if (isForeground) {
          unawaited(refresh());
        }
      })
      ..listen(networkAvailableProvider, (previous, isAvailable) {
        if (previous == false && isAvailable) {
          unawaited(refresh());
        }
      });
    if (account != null) {
      unawaited(_requests.add(() => _showStored(account)));
      unawaited(refresh());
    }
    return const CreditsUnread();
  }

  /// A failed refresh can leave an equal state behind. Its listeners still
  /// have to know, because they show how long ago the snapshot was fetched.
  @override
  bool updateShouldNotify(CreditsState previous, CreditsState next) => true;

  /// Completes with the result of a request that starts after this call.
  /// Calls that wait for the same running request share the next one.
  Future<void> refresh() {
    final account = _account;
    return account == null
        ? Future.value()
        : _waitingRefresh ??= _requests.add(() => _fetch(account));
  }

  /// `Account` has no `==`, so the same account signed in again is another
  /// session, and what belongs to the previous one is dropped.
  bool _isCurrent(Account account) =>
      ref.mounted && identical(ref.read(signedInAccountProvider), account);

  Future<void> _showStored(Account account) async {
    if (!_isCurrent(account)) {
      return;
    }
    final stored = await ref.read(creditSnapshotStoreProvider).read(account.id);
    if (_isCurrent(account)) {
      state = stored == null
          ? const CreditsLoading()
          : CreditsAvailable(stored);
    }
  }

  Future<void> _fetch(Account account) async {
    if (!_isCurrent(account)) {
      return;
    }
    _waitingRefresh = null;
    final result = await sendApiRequest(
      ref.read(apiClientProvider),
      '/v1/credits',
      method: 'GET',
    );
    if (!_isCurrent(account)) {
      return;
    }
    if (result case ApiAnswered(:final body)) {
      if (readCredits(body) case final credits?) {
        final fetchedAt = ref.read(appClockProvider).now().toUtc();
        state = CreditsAvailable(
          CreditSnapshot(credits: credits, fetchedAt: fetchedAt),
        );
        await ref
            .read(creditSnapshotStoreProvider)
            .write(accountId: account.id, response: body, fetchedAt: fetchedAt);
        return;
      }
    }
    state = switch (state) {
      final CreditsAvailable available => available.copyWith(
        mayBeOutdated: true,
      ),
      CreditsUnread() ||
      CreditsLoading() ||
      CreditsUnavailable() => CreditsUnavailable(readCreditsFailure(result)),
    };
  }
}
