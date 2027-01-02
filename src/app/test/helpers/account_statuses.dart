import 'package:app/app/core/account_status/account_status.dart';

const subscriptionStatus = AccountStatus(
  mayWrite: true,
  mayShare: true,
  mayTakeOverOwnership: false,
  refundLocked: false,
  reason: 'subscription',
);

/// Differs from [subscriptionStatus] in every field.
const unknownReasonStatus = AccountStatus(
  mayWrite: false,
  mayShare: false,
  mayTakeOverOwnership: true,
  refundLocked: true,
  reason: 'somethingNew',
);
