import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';

import '../../account_status/synced_account_status.dart';
import '../../api/problems/api_failure.dart';
import '../../api/requests/api_request_result.dart';
import '../../api/requests/send_api_request.dart';
import '../../time/server_wait.dart';
import '../subscription/customer_subscription.dart';
import '../subscription/subscription_status.dart';
import 'open_purchase_report.dart';
import 'purchase_report.dart';
import 'purchase_report_progress.dart';
import 'purchase_report_store.dart';

/// Reports the purchases of one signed-in account to the backend until a sync
/// confirms them. Never sends two reports at a time and, once [_isCurrent] is
/// `false`, none at all.
class PurchaseReportSession {
  PurchaseReportSession({
    required this._accountId,
    required this._isCurrent,
    required this._store,
    required this._apiClient,
    required this._syncNow,
    required this._readSubscription,
    required this._readSyncedStatus,
    required this._onProgress,
    required this._onConfirmed,
    required this._clock,
    required this._random,
  }) : _serverWait = ServerWait(_clock);

  final String _accountId;
  final bool Function() _isCurrent;
  final PurchaseReportStore _store;
  final Dio _apiClient;
  final Future<void> Function() _syncNow;
  final SubscriptionStatus Function() _readSubscription;
  final SyncedAccountStatus? Function() _readSyncedStatus;
  final void Function(PurchaseReportProgress) _onProgress;
  final void Function() _onConfirmed;
  final Clock _clock;
  final Random _random;
  final ServerWait _serverWait;
  late final _loading = _load();
  OpenPurchaseReport? _open;
  Timer? _timer;
  Future<bool>? _sending;
  var _isLoaded = false;
  var _isAttempting = false;
  var _isFollowUpDue = false;
  bool? _isOnSubscription;

  void start() => unawaited(_loading);

  void dispose() => _timer?.cancel();

  void reportCompleted(CustomerSubscription customer) {
    if (!_isCurrent()) {
      return;
    }
    final open = _open;
    final isRunning = customer.statusAt(_clock.now()) is! NoSubscription;
    if (!isRunning &&
        open != null &&
        open.report.awaitsConfirmation &&
        !open.report.isOlderThan(customer.requestedAt)) {
      reportNow();
      return;
    }
    _isLoaded = true;
    _begin(customer.requestedAt, awaitsConfirmation: isRunning);
  }

  /// Makes the next attempt now, or after a running one that fails or a wait
  /// the server asked for.
  void reportNow() {
    final open = _open;
    if (open == null || !_isCurrent()) {
      return;
    } else if (_isAttempting) {
      _isFollowUpDue = true;
    } else if (_serverWait.remaining() != null) {
      _scheduleNext(open, isRequested: true);
    } else {
      unawaited(_attempt(open));
    }
  }

  Future<void> reportBeforeDeletion() async {
    await _loading;
    final open = _open;
    if (open == null || open.report.acceptedAt != null || !_isCurrent()) {
      return;
    } else if (_isAttempting) {
      await _sending;
    } else if (_serverWait.remaining() == null) {
      await _attempt(open, syncsAfterwards: false);
    }
  }

  /// Checks what the current subscription and account status mean for the
  /// report, without sending anything for a confirmation.
  void onStatusChanged() {
    if (!_isLoaded || !_isCurrent()) {
      return;
    }
    final synced = _readSyncedStatus();
    final subscription = _readSubscription();
    final wasOnSubscription = _isOnSubscription;
    if (synced != null) {
      _isOnSubscription = synced.status?.isBasedOnSubscription ?? false;
    }
    final open = _open;
    if (open == null) {
      if (subscription is RunningSubscription &&
          isUnknownToBackend(subscription, synced?.status, _clock.now())) {
        _begin(subscription.requestedAt, awaitsConfirmation: true);
      }
    } else if (open.report.isConfirmedBy(synced)) {
      _close();
      _onConfirmed();
    } else if (open.report.isRefutedBy(subscription)) {
      if (open.report.acceptedAt == null) {
        _update(open, open.report.copyWith(awaitsConfirmation: false));
      } else {
        _close();
      }
    } else if (wasOnSubscription == false &&
        _isOnSubscription == true &&
        open.report.acceptedAt == null) {
      reportNow();
    }
  }

  Future<void> _load() async {
    final stored = await _store.read(_accountId);
    if (_isLoaded || !_isCurrent()) {
      return;
    }
    _isLoaded = true;
    if (stored != null) {
      _open = OpenPurchaseReport(stored, _random);
      _onProgress(stored.progress);
    }
    onStatusChanged();
    if (stored != null) {
      reportNow();
    }
  }

  void _begin(DateTime requestedAt, {required bool awaitsConfirmation}) {
    _timer?.cancel();
    final report = PurchaseReport(
      customerInfoRequestedAt: requestedAt,
      awaitsConfirmation: awaitsConfirmation,
    );
    _update(_open = OpenPurchaseReport(report, _random), report);
    reportNow();
  }

  void _update(OpenPurchaseReport open, PurchaseReport report) {
    open.report = report;
    _onProgress(report.progress);
    unawaited(_store.write(_accountId, report));
  }

  void _close() {
    _timer?.cancel();
    _open = null;
    _onProgress(PurchaseReportProgress.none);
    unawaited(_store.delete(_accountId));
  }

  Future<void> _attempt(
    OpenPurchaseReport open, {
    bool syncsAfterwards = true,
  }) async {
    _timer?.cancel();
    _isAttempting = true;
    _isFollowUpDue = false;
    final needsSync = await (_sending = _send(open));
    if (needsSync && syncsAfterwards && _isCurrent()) {
      await _syncNow();
    }
    _isAttempting = false;
    final current = _open;
    if (current == null || !_isCurrent()) {
      return;
    }
    if (!identical(current, open) || (_isFollowUpDue && !needsSync)) {
      reportNow();
    } else {
      _scheduleNext(current);
    }
  }

  /// Returns whether the answer is a reason to sync: the backend accepted the
  /// report, or the account is gone and the sync core has to end the session.
  Future<bool> _send(OpenPurchaseReport open) async {
    open.countAttempt();
    final result = await sendApiRequest(
      _apiClient,
      '/v1/users/me/purchases',
      method: 'POST',
    );
    if (!_isCurrent()) {
      return false;
    }
    switch (result) {
      case ApiAnswered():
        _accept(open);
        return true;
      case ApiRequestFailed(failure: ApiRejection(type: 'account-gone')):
        return true;
      case ApiRequestFailed(failure: ApiRejection(:final retryAfter?)):
        _serverWait.start(retryAfter);
      case ApiRequestFailed():
        break;
    }
    return false;
  }

  void _accept(OpenPurchaseReport open) {
    if (!identical(open, _open)) {
      return;
    } else if (!open.report.awaitsConfirmation) {
      _close();
    } else if (open.report.acceptedAt == null) {
      _update(open, open.report.copyWith(acceptedAt: _clock.now()));
    }
  }

  void _scheduleNext(OpenPurchaseReport open, {bool isRequested = false}) {
    _timer?.cancel();
    if (!open.hasAttemptsLeft && !open.report.takesLonger) {
      _update(open, open.report.copyWith(takesLonger: true));
    }
    if (open.hasAttemptsLeft || isRequested) {
      _timer = Timer(_serverWait.remaining() ?? open.nextDelay(), () {
        _serverWait.clear();
        reportNow();
      });
    }
  }
}
