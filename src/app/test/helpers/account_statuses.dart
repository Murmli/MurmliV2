import 'package:app/app/core/account_status/account_status.dart';

const subscriptionStatus = AccountStatus(
  mayWrite: true,
  mayShare: true,
  mayTakeOverOwnership: false,
  refundLocked: false,
  reason: 'subscription',
);

const creditsStatus = AccountStatus(
  mayWrite: true,
  mayShare: true,
  mayTakeOverOwnership: true,
  refundLocked: false,
  reason: 'credits',
);

const onlyWritingStatus = AccountStatus(
  mayWrite: true,
  mayShare: false,
  mayTakeOverOwnership: false,
  refundLocked: false,
  reason: 'somethingNew',
);

const readOnlyStatus = AccountStatus(
  mayWrite: false,
  mayShare: false,
  mayTakeOverOwnership: false,
  refundLocked: false,
  reason: 'none',
);

const refundLockedStatus = AccountStatus(
  mayWrite: false,
  mayShare: false,
  mayTakeOverOwnership: false,
  refundLocked: true,
  reason: 'none',
);

/// Differs from [subscriptionStatus] in every field.
const unknownReasonStatus = AccountStatus(
  mayWrite: false,
  mayShare: false,
  mayTakeOverOwnership: true,
  refundLocked: true,
  reason: 'somethingNew',
);
