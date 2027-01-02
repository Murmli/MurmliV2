import 'dart:math';

import '../../time/retry_backoff.dart';
import 'purchase_report.dart';

const _maximumAttempts = 6;

/// The current [report] of a purchase with the attempts it has left in this
/// process. A new purchase gets a new one.
class OpenPurchaseReport {
  OpenPurchaseReport(this.report, Random random)
    : _attemptsLeft = report.takesLonger ? 0 : _maximumAttempts,
      _backoff = RetryBackoff(random);

  PurchaseReport report;
  int _attemptsLeft;
  final RetryBackoff _backoff;

  bool get hasAttemptsLeft => _attemptsLeft > 0;

  /// Attempts beyond the last one are possible, only occasions cause them.
  void countAttempt() => _attemptsLeft = max(0, _attemptsLeft - 1);

  Duration nextDelay() => _backoff.nextDelay();
}
