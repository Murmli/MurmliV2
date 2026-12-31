import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../account_status/synced_account_status.dart';
import '../../account_status/synced_account_status_provider.dart';
import '../../api/api_client_provider.dart';
import '../../authentication/account.dart';
import '../../authentication/signed_in_account_provider.dart';
import '../../lifecycle/listen_for_return.dart';
import '../../sync/sync_scheduler.dart';
import '../../time/clock_provider.dart';
import '../subscription/customer_subscription.dart';
import '../subscription/purchases_account_provider.dart';
import 'purchase_confirmations_provider.dart';
import 'purchase_report_progress.dart';
import 'purchase_report_random_provider.dart';
import 'purchase_report_session.dart';
import 'purchase_report_store_provider.dart';

part 'purchase_reporter_provider.g.dart';

/// Reports purchases and restores to the backend and shows whether the last
/// one still waits for its confirmation. Reacts to occasions only while
/// something listens to it.
@Riverpod(keepAlive: true)
class PurchaseReporter extends _$PurchaseReporter {
  PurchaseReportSession? _session;

  @override
  PurchaseReportProgress build() {
    final account = ref.watch(signedInAccountProvider);
    if (account == null) {
      _session = null;
      return PurchaseReportProgress.none;
    }
    final session = _session = PurchaseReportSession(
      accountId: account.id,
      isCurrent: () =>
          ref.mounted && identical(ref.read(signedInAccountProvider), account),
      store: ref.watch(purchaseReportStoreProvider),
      apiClient: ref.watch(apiClientProvider),
      syncNow: () => ref.read(syncSchedulerProvider).syncNow(),
      readSubscription: () => ref.read(purchasesAccountProvider).subscription,
      readSyncedStatus: _readSyncedStatus,
      onProgress: (progress) => state = progress,
      onConfirmed: () => ref.read(purchaseConfirmationsProvider.notifier).add(),
      clock: ref.watch(appClockProvider),
      random: ref.watch(purchaseReportRandomProvider),
    )..start();
    ref
      ..onDispose(session.dispose)
      ..listen(purchasesAccountProvider, (_, _) => session.onStatusChanged())
      ..listen(
        syncedAccountStatusProvider,
        (_, _) => session.onStatusChanged(),
      );
    listenForReturn(ref, session.reportNow);
    return PurchaseReportProgress.none;
  }

  /// For the customer data in the result of a purchase or restore that
  /// [account] started, ignored once its session has ended. Only with a running
  /// subscription the state starts to wait.
  void reportCompleted(
    CustomerSubscription customer, {
    required Account? account,
  }) {
    if (identical(ref.read(signedInAccountProvider), account)) {
      _session?.reportCompleted(customer);
    }
  }

  void reportNow() => _session?.reportNow();

  /// Tries once to send a report the backend has not accepted yet, because
  /// nothing can send it after the deletion.
  Future<void> reportBeforeDeletion() async =>
      await _session?.reportBeforeDeletion();

  // While the provider loads for another account, it still holds the status
  // of the previous one.
  SyncedAccountStatus? _readSyncedStatus() {
    final synced = ref.read(syncedAccountStatusProvider);
    return synced.isLoading ? null : synced.value;
  }
}
