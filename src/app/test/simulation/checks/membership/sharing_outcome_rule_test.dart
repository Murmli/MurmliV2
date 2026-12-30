import 'package:flutter_test/flutter_test.dart';

import '../../environment/network_fault.dart';
import '../../environment/sharing/sharing_gate.dart';
import '../../recording/membership/membership_operation.dart';
import '../recorded_exchanges.dart';
import 'expected_membership.dart';
import 'sharing_attempt.dart';
import 'sharing_outcome_rule.dart';

typedef _Decision = ({
  MembershipOperationKind? kind,
  String? rejection,
  bool isReceived,
});

const _Decision _applied = (kind: null, rejection: null, isReceived: true);
const _Decision _lost = (kind: null, rejection: null, isReceived: false);
const _Decision _invitationCreated = (
  kind: MembershipOperationKind.createInvitation,
  rejection: null,
  isReceived: true,
);

_Decision _rejected(String rejection, {MembershipOperationKind? kind}) =>
    (kind: kind, rejection: rejection, isReceived: true);

void _recordRound(ExchangeRecorder recorder) => recorder.record();

void main() {
  /// The operations are of [kind], unless a decision names another.
  List<String> check(
    SharingOutcome outcome, {
    MembershipOperationKind kind = MembershipOperationKind.removeMember,
    List<_Decision> decisions = const [],
    void Function(ExchangeRecorder recorder) recordRounds = _recordRound,
    ScopeAccess access = ScopeAccess.member,
    bool isListShown = true,
    String? joinRejection,
    SharingFault? requestFault,
    NetworkFault? roundFault,
    bool repeatsAfterFailure = false,
    bool isOffline = false,
    String? rememberedInvitationId,
    Set<String> openInvitationIds = const {},
    bool hasFailedToRead = false,
  }) {
    final recorder = ExchangeRecorder()..record();
    for (final decision in decisions) {
      recorder.recordOperation(
        decision.kind ?? kind,
        invitationId: 'invitation',
        rejection: decision.rejection,
        isReceived: decision.isReceived,
      );
    }
    recordRounds(recorder);
    return checkSharingOutcome(
      SharingAttempt(
        deviceName: 'device a',
        userName: defaultUserName,
        kind: kind,
        outcome: outcome,
        operations: recorder.book.membershipOperations,
        listId: 'list',
        invitationId: 'invitation',
        rememberedInvitationId: rememberedInvitationId,
        hasFailedToRead: hasFailedToRead,
        requestFault: requestFault,
        roundFault: roundFault,
        repeatsAfterFailure: repeatsAfterFailure,
        isOffline: isOffline,
      ),
      view: (
        access: access,
        joinRejection: joinRejection,
        isInvitationOpen: openInvitationIds.contains,
      ),
      isListShown: isListShown,
      exchanges: recorder.book.exchanges,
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

    test('needs none for a list that is gone from the device', () {
      expect(check(SharingOutcome.done, isListShown: false), isEmpty);
      expect(
        check(
          SharingOutcome.done,
          decisions: [_rejected('scope-not-found')],
          access: ScopeAccess.missingScope,
          isListShown: false,
        ),
        isEmpty,
      );
      expect(
        check(SharingOutcome.done, access: ScopeAccess.none),
        isReportedAs(SharingOutcome.done),
      );
    });

    test('of a join or a revocation needs one even without the list', () {
      for (final kind in [
        MembershipOperationKind.join,
        MembershipOperationKind.revokeInvitation,
      ]) {
        expect(
          check(
            SharingOutcome.done,
            kind: kind,
            access: ScopeAccess.none,
            isListShown: false,
          ),
          isReportedAs(SharingOutcome.done),
        );
      }
    });

    test('needs a received answer to a round after the operation', () {
      final withoutAnswer = <void Function(ExchangeRecorder recorder)>[
        (_) {},
        (recorder) => recorder.record(isReceived: false),
        (recorder) => recorder.record(statusCode: 500),
        (recorder) => recorder.record(deviceName: 'device b'),
      ];
      for (final recordRounds in withoutAnswer) {
        expect(
          check(
            SharingOutcome.done,
            decisions: [_applied],
            recordRounds: recordRounds,
          ),
          isReportedAs(SharingOutcome.done),
        );
        expect(
          check(
            SharingOutcome.done,
            decisions: [_applied],
            recordRounds: recordRounds,
            roundFault: NetworkFault.requestLost,
          ),
          isEmpty,
        );
      }
    });

    test('of a revocation needs no round', () {
      expect(
        check(
          SharingOutcome.done,
          kind: MembershipOperationKind.revokeInvitation,
          decisions: [_applied],
          recordRounds: (_) {},
        ),
        isEmpty,
      );
    });

    test('of leaving takes the list away, also after a failed round', () {
      List<String> checkLeaving({required bool isListShown}) => check(
        SharingOutcome.done,
        kind: MembershipOperationKind.leave,
        decisions: [_applied],
        access: ScopeAccess.none,
        isListShown: isListShown,
        roundFault: NetworkFault.answerLost,
      );

      expect(checkLeaving(isListShown: false), isEmpty);
      expect(
        checkLeaving(isListShown: true),
        isReportedAs(SharingOutcome.done),
      );
    });

    test('of joining brings the list unless the access is gone again', () {
      List<String> checkJoining({
        bool isListShown = false,
        ScopeAccess access = ScopeAccess.member,
      }) => check(
        SharingOutcome.done,
        kind: MembershipOperationKind.join,
        decisions: [_applied],
        access: access,
        isListShown: isListShown,
      );

      expect(checkJoining(isListShown: true), isEmpty);
      expect(checkJoining(access: ScopeAccess.missingScope), isEmpty);
      expect(checkJoining(), isReportedAs(SharingOutcome.done));
    });
  });

  group('an invitation', () {
    List<String> checkShown({
      String? remembered,
      Set<String> open = const {'invitation'},
      List<_Decision> decisions = const [],
    }) => check(
      SharingOutcome.done,
      kind: MembershipOperationKind.createInvitation,
      rememberedInvitationId: remembered,
      openInvitationIds: open,
      decisions: decisions,
    );

    test('is new only after creating it', () {
      expect(checkShown(decisions: [_applied]), isEmpty);
      expect(checkShown(remembered: 'invitation'), isEmpty);
      expect(checkShown(), isNotEmpty);
      expect(
        checkShown(remembered: 'invitation', decisions: [_applied]),
        isNotEmpty,
      );
    });

    test('that the device remembers is shown only while it is open', () {
      expect(checkShown(remembered: 'invitation', open: {}), isNotEmpty);
    });

    test('is created only if the remembered one is no longer open', () {
      expect(checkShown(remembered: 'other', decisions: [_applied]), isEmpty);
      for (final (kind, outcome) in [
        (MembershipOperationKind.createInvitation, SharingOutcome.done),
        (
          MembershipOperationKind.revokeInvitation,
          SharingOutcome.invitationNotListed,
        ),
      ]) {
        expect(
          check(
            outcome,
            kind: kind,
            rememberedInvitationId: 'other',
            openInvitationIds: {
              'other',
              if (kind == MembershipOperationKind.createInvitation)
                'invitation',
            },
            decisions: [_invitationCreated],
          ),
          contains(contains('the remembered other is open')),
        );
      }
    });

    test('is missing from the list only if it is not open', () {
      List<String> checkMissing({required Set<String> open}) => check(
        SharingOutcome.invitationNotListed,
        kind: MembershipOperationKind.revokeInvitation,
        openInvitationIds: open,
        decisions: [_invitationCreated],
      );

      expect(checkMissing(open: {'other'}), isEmpty);
      expect(
        checkMissing(open: {'invitation'}),
        isReportedAs(SharingOutcome.invitationNotListed),
      );
    });

    test('that opening the sheet created is no revocation', () {
      List<String> checkRevocation(
        SharingOutcome outcome,
        List<_Decision> decisions,
      ) => check(
        outcome,
        kind: MembershipOperationKind.revokeInvitation,
        decisions: decisions,
      );

      expect(
        checkRevocation(SharingOutcome.done, [_invitationCreated, _applied]),
        isEmpty,
      );
      expect(
        checkRevocation(SharingOutcome.done, [_invitationCreated]),
        isReportedAs(SharingOutcome.done),
      );
      expect(
        checkRevocation(SharingOutcome.notOwner, [
          _rejected(
            'not-scope-owner',
            kind: MembershipOperationKind.createInvitation,
          ),
        ]),
        isEmpty,
      );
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
        kind: MembershipOperationKind.leave,
        decisions: [_applied],
        roundFault: NetworkFault.answerLost,
      ),
      isEmpty,
    );
    expect(
      check(
        SharingOutcome.leftBeforeSync,
        kind: MembershipOperationKind.leave,
        decisions: [_applied],
      ),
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
