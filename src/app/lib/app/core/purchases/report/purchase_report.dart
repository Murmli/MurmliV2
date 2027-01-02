import 'package:dart_mappable/dart_mappable.dart';

import '../../account_status/account_status.dart';
import '../../account_status/synced_account_status.dart';
import '../subscription/subscription_status.dart';
import 'purchase_report_progress.dart';

part 'purchase_report.mapper.dart';

/// A purchase or restore that is not settled with the backend yet.
@MappableClass()
class PurchaseReport with PurchaseReportMappable {
  const PurchaseReport({
    required this.customerInfoRequestedAt,
    required this.awaitsConfirmation,
    this.acceptedAt,
    this.takesLonger = false,
  });

  /// By the clock of RevenueCat, only comparable with its other times.
  final DateTime? customerInfoRequestedAt;

  /// When the backend first accepted the report, by the clock of the device.
  final DateTime? acceptedAt;
  final bool awaitsConfirmation;
  final bool takesLonger;

  PurchaseReportProgress get progress => switch (this) {
    PurchaseReport(awaitsConfirmation: false) => PurchaseReportProgress.none,
    PurchaseReport(takesLonger: true) => PurchaseReportProgress.takesLonger,
    PurchaseReport() => PurchaseReportProgress.waiting,
  };

  /// A status from before the acceptance can belong to an earlier
  /// subscription.
  bool isConfirmedBy(SyncedAccountStatus? synced) {
    final acceptedAt = this.acceptedAt;
    final lastSyncedAt = synced?.lastSyncedAt;
    return acceptedAt != null &&
        lastSyncedAt != null &&
        lastSyncedAt.isAfter(acceptedAt) &&
        (synced?.status?.isBasedOnSubscription ?? false);
  }

  bool isRefutedBy(SubscriptionStatus subscription) =>
      awaitsConfirmation &&
      subscription is NoSubscription &&
      isOlderThan(subscription.requestedAt);

  bool isOlderThan(DateTime requestedAt) =>
      customerInfoRequestedAt?.isBefore(requestedAt) ?? true;

  /// Leaves out the purchase data.
  @override
  String toString() => 'PurchaseReport';
}

/// Whether the SDK shows a subscription that the account status should name
/// but does not, for example because the app ended during the purchase.
bool isUnknownToBackend(
  RunningSubscription subscription,
  AccountStatus? status,
  DateTime now,
) =>
    status != null &&
    !status.isBasedOnSubscription &&
    !status.refundLocked &&
    (subscription.endsOrRenewsAt?.isAfter(now) ?? true);
