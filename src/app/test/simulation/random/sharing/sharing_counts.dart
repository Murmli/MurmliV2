import 'package:flutter_test/flutter_test.dart';

import '../../checks/history/sharing_overlap.dart';
import '../../checks/membership/sharing_attempt.dart';
import '../../checks/membership/sharing_effect.dart';
import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import '../occurrence_counts.dart';
import 'random_sharing.dart';

enum SharingDecision {
  applied,
  scopeNotFound('scope-not-found'),
  notScopeOwner('not-scope-owner'),
  memberNotFound('member-not-found'),
  ownerCannotLeave('owner-cannot-leave'),
  ownershipOfferNotFound('ownership-offer-not-found'),
  invitationLimitReached('invitation-limit-reached'),
  invitationNotFound('invitation-not-found'),
  invitationExpired('invitation-expired'),
  accountMayNotShare('account-may-not-share'),
  accountMayNotTakeOverOwnership('account-may-not-take-over-ownership');

  const SharingDecision([this.rejection]);

  final String? rejection;
}

class SharingCounts {
  SharingCounts({SharingCounts? total})
    : operations = OccurrenceCounts(
        MembershipOperationKind.values,
        total: total?.operations,
      ),
      decisions = OccurrenceCounts(
        SharingDecision.values,
        total: total?.decisions,
      ),
      outcomes = OccurrenceCounts(
        SharingOutcome.values,
        total: total?.outcomes,
      ),
      requestFaults = OccurrenceCounts(
        SharingFault.values,
        total: total?.requestFaults,
      ),
      roundFaults = OccurrenceCounts(
        sharingRoundFaults,
        total: total?.roundFaults,
      ),
      effects = OccurrenceCounts(SharingEffect.values, total: total?.effects),
      overlaps = OccurrenceCounts(
        SharingOverlap.values,
        total: total?.overlaps,
      );

  final OccurrenceCounts<MembershipOperationKind> operations;
  final OccurrenceCounts<SharingDecision> decisions;
  final OccurrenceCounts<SharingOutcome> outcomes;
  final OccurrenceCounts<SharingFault> requestFaults;
  final OccurrenceCounts<NetworkFault> roundFaults;
  final OccurrenceCounts<SharingEffect> effects;
  final OccurrenceCounts<SharingOverlap> overlaps;

  void addAttempt(SharingAttempt attempt) {
    operations.add(attempt.kind);
    outcomes.add(attempt.outcome);
    if (attempt.requestFault case final fault?) {
      requestFaults.add(fault);
    }
    if (attempt.roundFault case final fault?) {
      roundFaults.add(fault);
    }
    for (final operation in attempt.operations) {
      decisions.add(
        SharingDecision.values.singleWhere(
          (decision) => decision.rejection == operation.rejection,
          orElse: () => fail(
            'operations: ${operation.deviceName}: the server rejected '
            '${operation.kind.name} with the unexpected '
            '${operation.rejection}',
          ),
        ),
      );
    }
  }

  List<(String, OccurrenceCounts<Enum>)> get named => [
    ('Sharing operations', operations),
    ('Decisions about sharing', decisions),
    ('Outcomes of sharing', outcomes),
    ('Faults of sharing requests', requestFaults),
    ('Faults of the rounds of sharing', roundFaults),
    ('Rare sequences of sharing', effects),
  ];
}
