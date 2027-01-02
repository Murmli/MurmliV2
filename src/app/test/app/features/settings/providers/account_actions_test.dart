import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/storage/preference_keys.dart';
import 'package:app/app/core/storage/shared_preferences_provider.dart';
import 'package:app/app/features/settings/providers/account_actions_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';
import '../../../core/purchases/report/purchase_report_test_setup.dart';
import '../../../core/sync/live/sync_scheduler_test_setup.dart' show settle;
import '../../credits/credits_test_setup.dart' show unavailable;

const _report = 'POST /v1/users/me/purchases $accountId';
const _deletion = 'DELETE /v1/users/me $accountId';
const _otherAccountId = '0198c5a4-2f6e-7b1d-9c3a-000000000002';

extension on PurchaseReportTestApp {
  /// Leaves a report the backend has not accepted.
  void startWithOpenReport() {
    start();
    answerPurchase = unavailable;
    purchase();
    elapse(const Duration(milliseconds: 100));
    requests.clear();
  }

  AccountDeletionResult delete({
    Duration within = const Duration(milliseconds: 100),
  }) {
    final deletion = container.read(accountActionsProvider.notifier).delete();
    elapse(within);
    return settle(async, deletion);
  }

  /// Starts a deletion whose report stays unanswered and ends the session
  /// while it waits.
  Future<AccountDeletionResult> signOutDuringDeletion() {
    startWithOpenReport();
    answerPurchase = leaveUnanswered;
    final deletion = container.read(accountActionsProvider.notifier).delete();
    elapse(const Duration(seconds: 1));
    expect(requests, [_report]);
    signOut();
    return deletion;
  }

  AccountDeletionResult finish(Future<AccountDeletionResult> deletion) {
    elapse(const Duration(seconds: 61));
    return settle(async, deletion);
  }

  void keepDeletionUndoLonger() => settle(
    async,
    container
        .read(sharedPreferencesProvider)
        .setBool(PreferenceKeys.longerDeletionUndo, true),
  );

  bool? get keepsDeletionUndoLonger => container
      .read(sharedPreferencesProvider)
      .getBool(PreferenceKeys.longerDeletionUndo);

  Iterable<String> get deletions =>
      requests.where((request) => request.startsWith('DELETE'));

  Iterable<String> get requestsUntilDeletion =>
      requests.take(requests.indexOf(_deletion) + 1);
}

void main() {
  purchaseReportTest('deleting the account reports an open purchase first and '
      'leaves nothing of it', (app) {
    app
      ..startWithOpenReport()
      ..answerPurchase = accept;

    expect(app.delete(), AccountDeletionResult.deleted);

    expect(app.requestsUntilDeletion, [_report, _deletion]);
    app.elapse(const Duration(minutes: 1));
    expect(app.storedReports(), isEmpty);
    expect(app.requests, hasLength(2));
  });

  for (final (description, answer, within) in [
    ('fails', unavailable, const Duration(milliseconds: 100)),
    ('stays unanswered', leaveUnanswered, const Duration(seconds: 61)),
  ]) {
    purchaseReportTest('the account is deleted even when the report '
        '$description', (app) {
      app
        ..startWithOpenReport()
        ..answerPurchase = answer;

      expect(app.delete(within: within), AccountDeletionResult.deleted);

      expect(app.requests.where((request) => request == _report), hasLength(1));
      expect(app.storedReports(), isEmpty);
    });
  }

  purchaseReportTest('the deletion waits for a running report instead of '
      'sending a second one', (app) {
    Future<ResponseBody> acceptSlowly(RequestOptions request) async {
      await Future<void>.delayed(const Duration(seconds: 5));
      return accept(request);
    }

    app
      ..start()
      ..requests.clear()
      ..answerPurchase = acceptSlowly
      ..purchase()
      ..elapse(const Duration(seconds: 1));
    expect(app.requests, [_report]);

    final deletion = app.container
        .read(accountActionsProvider.notifier)
        .delete();
    app.elapse(const Duration(seconds: 3));
    expect(app.requests, [_report]);

    app.elapse(const Duration(seconds: 2));
    expect(settle(app.async, deletion), AccountDeletionResult.deleted);
    expect(app.requestsUntilDeletion, [_report, _deletion]);
  });

  purchaseReportTest('no report is sent while the server asks to '
      'wait', (app) {
    app
      ..start()
      ..answerPurchase = problem(429, 'rate-limited', retryAfterSeconds: 30)
      ..purchase()
      ..elapse(const Duration(milliseconds: 100))
      ..requests.clear()
      ..delete();

    expect(app.requests, [_deletion]);
  });

  purchaseReportTest('an accepted report is not sent again', (app) {
    app
      ..start()
      ..purchase()
      ..elapse(const Duration(milliseconds: 100))
      ..requests.clear()
      ..delete();

    expect(app.requests, [_deletion]);
  });

  purchaseReportTest('an account that signs in during the report is not '
      'deleted and keeps its device data', (app) {
    final deletion = app.signOutDuringDeletion();
    app
      ..signInAs(_otherAccountId)
      ..keepDeletionUndoLonger();

    expect(app.finish(deletion), AccountDeletionResult.sessionEnded);

    expect(app.deletions, isEmpty);
    expect(app.keepsDeletionUndoLonger, isTrue);
  });

  purchaseReportTest('a session that ends during the report removes the '
      'device data without a deletion request', (app) {
    final deletion = app.signOutDuringDeletion();
    app.keepDeletionUndoLonger();

    expect(app.finish(deletion), AccountDeletionResult.sessionEnded);

    expect(app.deletions, isEmpty);
    expect(app.keepsDeletionUndoLonger, isNull);
  });
}
