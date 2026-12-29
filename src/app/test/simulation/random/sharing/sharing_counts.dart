import '../../../../tool/sync_simulation/arguments.dart';
import '../../checks/membership/sharing_attempt.dart';
import '../../checks/membership/sharing_effect.dart';
import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import '../disturbances/random_fault.dart';
import '../occurrence_counts.dart';

/// What the server decided about one request.
enum SharingDecision {
  applied,
  scopeNotFound('scope-not-found'),
  notScopeOwner('not-scope-owner'),
  memberNotFound('member-not-found'),
  ownerCannotLeave('owner-cannot-leave'),
  ownershipOfferNotFound('ownership-offer-not-found'),
  invitationLimitReached('invitation-limit-reached'),
  invitationNotFound('invitation-not-found'),
  invitationExpired('invitation-expired');

  const SharingDecision([this.rejection]);

  final String? rejection;
}

/// How often the operations on shared lists and their faults occurred.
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
        faultsOf(SimulationMode.sequential),
        total: total?.roundFaults,
      ),
      effects = OccurrenceCounts(SharingEffect.values, total: total?.effects);

  final OccurrenceCounts<MembershipOperationKind> operations;
  final OccurrenceCounts<SharingDecision> decisions;
  final OccurrenceCounts<SharingOutcome> outcomes;
  final OccurrenceCounts<SharingFault> requestFaults;
  final OccurrenceCounts<NetworkFault> roundFaults;
  final OccurrenceCounts<SharingEffect> effects;

  void addAttempt(SharingAttempt attempt) {
    addOperations(attempt.kind, attempt.operations);
    outcomes.add(attempt.outcome);
    if (attempt.requestFault case final fault?) {
      requestFaults.add(fault);
    }
    if (attempt.roundFault case final fault?) {
      roundFaults.add(fault);
    }
    switch (attempt.outcome) {
      case SharingOutcome.invitationEnded:
        effects.add(SharingEffect.joinWithEndedInvitation);
      case SharingOutcome.invitationExpired:
        effects.add(SharingEffect.joinWithExpiredInvitation);
      case _:
        break;
    }
  }

  /// Counts the [kind] once, whatever it asked the server for.
  void addOperations(
    MembershipOperationKind kind,
    List<MembershipOperation> requested,
  ) {
    operations.add(kind);
    for (final operation in requested) {
      decisions.add(
        SharingDecision.values.singleWhere(
          (decision) => decision.rejection == operation.rejection,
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
