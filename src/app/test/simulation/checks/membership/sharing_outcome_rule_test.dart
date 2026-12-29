import 'package:flutter_test/flutter_test.dart';

import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import '../recorded_exchanges.dart';
import 'expected_membership.dart';
import 'sharing_attempt.dart';
import 'sharing_outcome_rule.dart';

typedef _Decision = ({String? rejection, bool isReceived});

const _Decision _applied = (rejection: null, isReceived: true);
const _Decision _lost = (rejection: null, isReceived: false);

_Decision _rejected(String rejection) =>
    (rejection: rejection, isReceived: true);

void main() {
  List<String> check(
    SharingOutcome outcome, {
    MembershipOperationKind kind = MembershipOperationKind.leave,
    List<_Decision> decisions = const [],
    ScopeAccess access = ScopeAccess.member,
    String? joinRejection,
    SharingFault? requestFault,
    NetworkFault? roundFault,
    bool repeatsAfterFailure = false,
    bool isOffline = false,
    bool isInvitationNew = false,
    bool hasFailedToRead = false,
  }) {
    final recorder = ExchangeRecorder();
    for (final (:rejection, :isReceived) in decisions) {
      recorder.recordOperation(
        kind,
        invitationId: 'invitation',
        rejection: rejection,
        isReceived: isReceived,
      );
    }
    return checkSharingOutcome(
      SharingAttempt(
        deviceName: 'device a',
        userName: defaultUserName,
        kind: kind,
        outcome: outcome,
        operations: recorder.book.membershipOperations,
        listId: 'list',
        invitationId: 'invitation',
        isInvitationNew: isInvitationNew,
        hasFailedToRead: hasFailedToRead,
        requestFault: requestFault,
        roundFault: roundFault,
        repeatsAfterFailure: repeatsAfterFailure,
        isOffline: isOffline,
      ),
      access: access,
      joinRejection: joinRejection,
    );
  }

  Matcher isReportedAs(SharingOutcome outcome) =>
      contains(allOf(contains('device a'), contains(outcome.name)));

  group('success', () {
    test('needs an applied operation', () {
      expect(check(SharingOutcome.done, decisions: [_applied]), isEmpty);
      for (final decisions in [
        <_Decision>[],
        [_lost],
        [_rejected('scope-not-found')],
      ]) {
        expect(
          check(SharingOutcome.done, decisions: decisions),
          isReportedAs(SharingOutcome.done),
        );
      }
    });

    test('needs none for a list that is already gone', () {
      expect(check(SharingOutcome.done, access: ScopeAccess.none), isEmpty);
      expect(
        check(
          SharingOutcome.done,
          decisions: [_rejected('scope-not-found')],
          access: ScopeAccess.missingScope,
        ),
        isEmpty,
      );
    });

    test('shows a new invitation only after creating it', () {
      List<String> checkInvitation({
        required bool isNew,
        required List<_Decision> decisions,
      }) => check(
        SharingOutcome.done,
        kind: MembershipOperationKind.createInvitation,
        isInvitationNew: isNew,
        decisions: decisions,
      );

      expect(checkInvitation(isNew: true, decisions: [_applied]), isEmpty);
      expect(checkInvitation(isNew: false, decisions: []), isEmpty);
      expect(checkInvitation(isNew: true, decisions: []), isNotEmpty);
      expect(checkInvitation(isNew: false, decisions: [_applied]), isNotEmpty);
    });
  });

  test('a rejection leads only to its own outcome', () {
    const rejections = {
      SharingOutcome.notOwner: 'not-scope-owner',
      SharingOutcome.invitationLimitReached: 'invitation-limit-reached',
      SharingOutcome.memberAlreadyGone: 'member-not-found',
      SharingOutcome.ownerCannotLeave: 'owner-cannot-leave',
      SharingOutcome.offerGone: 'ownership-offer-not-found',
    };
    for (final MapEntry(key: outcome, value: ownRejection)
        in rejections.entries) {
      for (final rejection in rejections.values) {
        expect(
          check(outcome, decisions: [_rejected(rejection)]),
          rejection == ownRejection ? isEmpty : isReportedAs(outcome),
        );
      }
    }
  });

  group('without an answer', () {
    for (final (outcome, fault) in [
      (SharingOutcome.unanswered, SharingFault.requestLost),
      (SharingOutcome.unanswered, SharingFault.answerLost),
      (SharingOutcome.failed, SharingFault.serverUnavailable),
      (SharingOutcome.failed, SharingFault.errorAfterProcessing),
    ]) {
      test('${outcome.name} needs a cause such as ${fault.name}', () {
        expect(check(outcome, requestFault: fault), isEmpty);
        expect(check(outcome), isReportedAs(outcome));
        expect(
          check(outcome, requestFault: fault, repeatsAfterFailure: true),
          isReportedAs(outcome),
        );
      });
    }

    test('an offline device gets nothing, whether it tries twice or not', () {
      for (final outcome in [
        SharingOutcome.unanswered,
        SharingOutcome.notSynced,
      ]) {
        expect(
          check(outcome, isOffline: true, repeatsAfterFailure: true),
          isEmpty,
        );
      }
      expect(
        check(SharingOutcome.failed, isOffline: true),
        isReportedAs(SharingOutcome.failed),
      );
    });
  });

  test('notSynced ends the operation before its request', () {
    const fault = NetworkFault.requestLost;

    expect(check(SharingOutcome.notSynced, roundFault: fault), isEmpty);
    expect(
      check(SharingOutcome.notSynced),
      isReportedAs(SharingOutcome.notSynced),
    );
    expect(
      check(SharingOutcome.notSynced, roundFault: fault, decisions: [_applied]),
      isReportedAs(SharingOutcome.notSynced),
    );
  });

  test('a round that failed after leaving leaves the list behind', () {
    expect(
      check(
        SharingOutcome.leftBeforeSync,
        decisions: [_applied],
        roundFault: NetworkFault.answerLost,
      ),
      isEmpty,
    );
    expect(
      check(SharingOutcome.leftBeforeSync, decisions: [_applied]),
      isReportedAs(SharingOutcome.leftBeforeSync),
    );
  });

  test('a joined list is late after a failed round or its own deletion', () {
    List<String> checkDelay({
      NetworkFault? roundFault,
      ScopeAccess access = ScopeAccess.member,
    }) => check(
      SharingOutcome.listDelayed,
      kind: MembershipOperationKind.join,
      decisions: [_applied],
      roundFault: roundFault,
      access: access,
    );

    expect(checkDelay(roundFault: NetworkFault.requestLost), isEmpty);
    expect(checkDelay(access: ScopeAccess.missingScope), isEmpty);
    expect(checkDelay(), isReportedAs(SharingOutcome.listDelayed));
  });

  test('the preview of an invitation ends like joining with it', () {
    List<String> checkJoin(SharingOutcome outcome, String? joinRejection) =>
        check(
          outcome,
          kind: MembershipOperationKind.join,
          joinRejection: joinRejection,
        );

    expect(
      checkJoin(SharingOutcome.invitationEnded, 'invitation-not-found'),
      isEmpty,
    );
    expect(
      checkJoin(SharingOutcome.invitationExpired, 'invitation-expired'),
      isEmpty,
    );
    expect(
      checkJoin(SharingOutcome.invitationEnded, null),
      isReportedAs(SharingOutcome.invitationEnded),
    );
    expect(
      checkJoin(SharingOutcome.invitationExpired, 'invitation-not-found'),
      isReportedAs(SharingOutcome.invitationExpired),
    );
  });

  test('the list of the invitations fails only without the right to it', () {
    List<String> checkReading(SharingOutcome outcome, ScopeAccess access) =>
        check(
          outcome,
          kind: MembershipOperationKind.createInvitation,
          hasFailedToRead: true,
          access: access,
        );

    expect(checkReading(SharingOutcome.notOwner, ScopeAccess.member), isEmpty);
    expect(checkReading(SharingOutcome.failed, ScopeAccess.none), isEmpty);
    expect(
      checkReading(SharingOutcome.notOwner, ScopeAccess.owner),
      isReportedAs(SharingOutcome.notOwner),
    );
    expect(
      checkReading(SharingOutcome.failed, ScopeAccess.owner),
      isReportedAs(SharingOutcome.failed),
    );
  });
}
