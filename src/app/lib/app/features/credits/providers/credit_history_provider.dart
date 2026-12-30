import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/api/api_client_provider.dart';
import '../../../core/api/problems/api_failure.dart';
import '../../../core/api/requests/api_request_result.dart';
import '../../../core/api/requests/send_api_request.dart';
import '../../../core/authentication/account.dart';
import '../../../core/authentication/signed_in_account_provider.dart';
import '../../../core/lifecycle/app_foreground_provider.dart';
import '../../../core/network/network_available_provider.dart';
import '../data/credit_bookings_reader.dart';
import '../data/credits_failure_reader.dart';
import '../models/credit_booking_page.dart';
import '../models/credit_history_state.dart';

part 'credit_history_provider.g.dart';

/// The bookings of the signed-in account, page by page, only in memory and
/// only while someone listens.
@riverpod
class CreditHistory extends _$CreditHistory {
  Account? _account;

  /// Identifies the bookings being loaded or shown. An answer that arrives
  /// after it changed belongs to earlier ones.
  Object? _attempt;
  Future<void>? _runningReload;
  String? _nextCursor;

  /// Whether a rejected cursor has restarted the history and no older page has
  /// loaded since. Another restart would loop while the server rejects every
  /// cursor.
  var _hasRestartedAfterRejection = false;

  @override
  CreditHistoryState build() {
    _account = ref.watch(signedInAccountProvider);
    _attempt = null;
    _runningReload = null;
    _nextCursor = null;
    _hasRestartedAfterRejection = false;
    ref
      ..listen(appForegroundProvider, (_, isForeground) {
        if (isForeground) {
          unawaited(_restart());
        }
      })
      ..listen(networkAvailableProvider, (previous, isAvailable) {
        if (previous == false &&
            isAvailable &&
            (_runningReload != null || state is CreditHistoryFailed)) {
          unawaited(_restart());
        }
      });
    unawaited(_restart());
    return const CreditHistoryLoading();
  }

  /// Starts again with the first page and drops every answer still on its way.
  /// The bookings shown stay until the result is there. Completes with the
  /// result of the latest reload.
  Future<void> reload() {
    _hasRestartedAfterRejection = false;
    return _restart();
  }

  Future<void> _restart() {
    if (_account == null) {
      return Future.value();
    }
    final attempt = _attempt = Object();
    return _runningReload = _loadFirstPage(attempt);
  }

  /// Does nothing while the next page is loading and after the last one. A
  /// rejected cursor starts again with the first page, but only once until an
  /// older page loads or [reload] is called.
  Future<void> loadOlder() async {
    final loaded = state;
    if (loaded is! CreditHistoryLoaded ||
        loaded.olderBookings == OlderCreditBookings.none ||
        loaded.olderBookings == OlderCreditBookings.loading) {
      return;
    }
    final attempt = _attempt;
    state = loaded.copyWith(olderBookings: OlderCreditBookings.loading);
    final result = await _request(cursor: _nextCursor);
    if (!_isCurrent(attempt)) {
      return;
    }
    if (result
        case ApiRequestFailed(failure: ApiRejection(type: 'invalid-request'))
        when !_hasRestartedAfterRejection) {
      _hasRestartedAfterRejection = true;
      return _restart();
    }
    final page = _readPage(result);
    if (page == null) {
      state = loaded.copyWith(olderBookings: OlderCreditBookings.failed);
      return;
    }
    _hasRestartedAfterRejection = false;
    _show(page.copyWith(bookings: [...loaded.bookings, ...page.bookings]));
  }

  bool _isCurrent(Object? attempt) =>
      ref.mounted &&
      identical(attempt, _attempt) &&
      identical(ref.read(signedInAccountProvider), _account);

  Future<void> _loadFirstPage(Object attempt) async {
    final result = await _request();
    if (!identical(attempt, _attempt)) {
      return _runningReload;
    }
    if (!_isCurrent(attempt)) {
      return;
    }
    // An older page requested during this reload belongs to the bookings that
    // are replaced now.
    _attempt = Object();
    _runningReload = null;
    final page = _readPage(result);
    if (page == null) {
      state = CreditHistoryFailed(readCreditsFailure(result));
    } else {
      _show(page);
    }
  }

  void _show(CreditBookingPage page) {
    _nextCursor = page.nextCursor;
    state = CreditHistoryLoaded(
      bookings: page.bookings,
      olderBookings: page.nextCursor == null
          ? OlderCreditBookings.none
          : OlderCreditBookings.available,
    );
  }

  CreditBookingPage? _readPage(ApiRequestResult result) => switch (result) {
    ApiAnswered(:final body) => readCreditBookings(body),
    ApiRequestFailed() => null,
  };

  Future<ApiRequestResult> _request({String? cursor}) => sendApiRequest(
    ref.read(apiClientProvider),
    '/v1/credits/bookings',
    method: 'GET',
    queryParameters: {'cursor': ?cursor},
  );
}
