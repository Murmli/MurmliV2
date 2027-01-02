import 'package:app/app/core/account_status/account_rights_provider.dart';
import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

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

/// Replaces the synced status of an app that has completed its first sync and
/// keeps the rights awake like the start of the app. With [settle] false only
/// one frame passes, so holds and messages keep their remaining time.
Future<void> storeAccountStatus(
  WidgetTester tester,
  ProviderContainer container,
  AccountStatus status, {
  bool settle = true,
}) async {
  container.listen(accountRightsProvider, (_, _) {});
  final database = container.read(appDatabaseProvider);
  await tester.runAsync(
    () => database
        .into(database.accountStatuses)
        .insertOnConflictUpdate(
          AccountStatusesCompanion.insert(
            scopeId: 'personal',
            mayWrite: status.mayWrite,
            mayShare: status.mayShare,
            mayTakeOverOwnership: status.mayTakeOverOwnership,
            refundLocked: status.refundLocked,
            reason: status.reason,
          ),
        ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}
