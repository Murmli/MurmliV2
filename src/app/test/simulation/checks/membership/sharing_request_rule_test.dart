import 'package:flutter_test/flutter_test.dart';

import '../../recording/membership/membership_operation.dart';
import '../recorded_exchanges.dart';
import 'sharing_attempt.dart';
import 'sharing_request_rule.dart';

void main() {
  late ExchangeRecorder recorder;

  setUp(() => recorder = ExchangeRecorder());

  List<String> check(
    MembershipOperationKind kind, {
    String? listId = 'list',
    String? memberId,
    String? displayName,
    String? invitationId,
  }) => checkSharingRequests(
    SharingAttempt(
      deviceName: 'device a',
      userName: defaultUserName,
      kind: kind,
      outcome: SharingOutcome.done,
      operations: recorder.book.membershipOperations,
      listId: listId,
      memberId: memberId,
      displayName: displayName,
      invitationId: invitationId,
    ),
  );

  Matcher names(String requested, {required String insteadOf}) => equals([
    allOf(contains('device a'), contains('$requested instead of $insteadOf')),
  ]);

  test('an operation concerns the chosen member', () {
    for (final kind in [
      MembershipOperationKind.removeMember,
      MembershipOperationKind.offerOwnership,
    ]) {
      recorder = ExchangeRecorder()..recordOperation(kind, memberId: 'ben');

      expect(check(kind, memberId: 'ben'), isEmpty);
      expect(check(kind, memberId: 'cleo'), names('ben', insteadOf: 'cleo'));
    }
  });

  test('every try concerns the chosen list', () {
    recorder
      ..recordOperation(MembershipOperationKind.leave, scopeId: 'other')
      ..recordOperation(MembershipOperationKind.leave);

    expect(
      check(MembershipOperationKind.leave),
      names('other', insteadOf: 'list'),
    );
  });

  test('a join and a revocation concern the chosen invitation', () {
    for (final kind in [
      MembershipOperationKind.join,
      MembershipOperationKind.revokeInvitation,
    ]) {
      recorder = ExchangeRecorder()..recordOperation(kind, invitationId: 'old');

      expect(check(kind, invitationId: 'old'), isEmpty);
      expect(check(kind, invitationId: 'new'), names('old', insteadOf: 'new'));
    }
  });

  test('a name is the chosen one', () {
    const kind = MembershipOperationKind.changeDisplayName;
    recorder.recordOperation(kind, scopeId: null, displayName: 'Ben');

    expect(check(kind, listId: null, displayName: 'Ben'), isEmpty);
    expect(
      check(kind, listId: null, displayName: 'Benno'),
      names('Ben', insteadOf: 'Benno'),
    );
  });

  test('only revoking may also create an invitation, to the same list', () {
    const creation = MembershipOperationKind.createInvitation;
    const revocation = MembershipOperationKind.revokeInvitation;
    recorder.recordOperation(creation, invitationId: 'created');

    expect(check(creation, invitationId: 'created'), isEmpty);
    expect(check(revocation, invitationId: 'chosen'), isEmpty);
    expect(
      check(revocation, listId: 'other', invitationId: 'chosen'),
      names('list', insteadOf: 'other'),
    );
    expect(check(MembershipOperationKind.endSharing), [
      contains('endSharing also requested createInvitation'),
    ]);
  });
}
