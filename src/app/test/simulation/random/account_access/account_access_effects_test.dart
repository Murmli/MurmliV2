import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import '../../checks/recorded_sharing.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import 'account_access.dart';
import 'account_access_effects.dart';

void main() {
  late SharingRecorder recorder;
  late List<RecordedAccountAccess> recorded;

  setUp(() {
    recorder = SharingRecorder();
    recorded = [];
  });

  EventSpan nextSpan() =>
      EventSpan(recorder.book.takeTick(), recorder.book.takeTick());

  void change(
    AccountAccess access, {
    Person person = anna,
    EventSpan? span,
    bool isNewAccount = false,
  }) => recorded.add((
    userName: person.userName,
    access: access,
    span: span ?? nextSpan(),
    isNewAccount: isNewAccount,
  ));

  void startNewAccount() => change(fullAccountAccess, isNewAccount: true);

  Iterable<AccountAccessEffect> effects() =>
      accountAccessEffectsIn(recorder.book, recorded).where(
        (effect) =>
            effect != AccountAccessEffect.endedWithAllRights &&
            effect != AccountAccessEffect.endedWithMissingRight,
      );

  void reject(Json command, {bool isReceived = true}) => recorder.record(
    commands: [command],
    results: [resultOf(command, 'rejected', reason: 'accountMayNotWrite')],
    isReceived: isReceived,
  );

  group('accountAccessChangesIn', () {
    test('counts every right that changed', () {
      change(withoutWriting);
      change(withoutSharing);
      change(withoutTakingOver, person: ben);
      change(fullAccountAccess);

      expect(accountAccessChangesIn(recorded), [
        AccountAccessChangeKind.lostWriting,
        AccountAccessChangeKind.regainedWriting,
        AccountAccessChangeKind.lostSharing,
        AccountAccessChangeKind.lostTakingOver,
        AccountAccessChangeKind.regainedSharing,
      ]);
    });

    test('a new account neither regains nor keeps a loss', () {
      change(withoutWriting);
      startNewAccount();
      change(withoutWriting);

      expect(accountAccessChangesIn(recorded), [
        AccountAccessChangeKind.lostWriting,
        AccountAccessChangeKind.lostWriting,
      ]);
    });
  });

  group('accountAccessOverlapsIn', () {
    test('counts a change once for each kind of request of its account', () {
      recorder
        ..record(span: const EventSpan(1, 10))
        ..record(span: const EventSpan(2, 9))
        ..operate(
          anna,
          MembershipOperationKind.leave,
          span: const EventSpan(3, 5),
        );
      change(withoutWriting, span: const EventSpan(4, 6));
      change(fullAccountAccess, span: const EventSpan(7, 8));

      expect(accountAccessOverlapsIn(recorder.book, recorded), [
        AccountAccessOverlap.changeBesideExchange,
        AccountAccessOverlap.changeBesideOperation,
        AccountAccessOverlap.changeBesideExchange,
      ]);
    });

    test('ignores other accounts and requests before or after', () {
      recorder
        ..record(span: const EventSpan(1, 2))
        ..record(userName: ben.userName, span: const EventSpan(3, 6))
        ..record(span: const EventSpan(7, 8));
      change(withoutWriting, span: const EventSpan(4, 5));

      expect(accountAccessOverlapsIn(recorder.book, recorded), isEmpty);
    });
  });

  group('accountAccessEffectsIn', () {
    test('counts the first command applied after a rejection', () {
      change(withoutWriting);
      reject(renameItem('rejected'));
      change(fullAccountAccess);
      recorder
        ..record(commands: [renameItem('first')])
        ..record(commands: [renameItem('second')]);

      expect(effects(), [AccountAccessEffect.appliedAfterReturn]);
    });

    test('a list deletion or another device shows no return', () {
      change(withoutWriting);
      reject(renameItem('rejected'));
      recorder
        ..record(commands: [deleteList])
        ..record(deviceName: 'device b', commands: [renameItem('applied')]);

      expect(effects(), isEmpty);
    });

    test('a rejection the device never received shows no return', () {
      change(withoutWriting);
      reject(renameItem('lost'), isReceived: false);
      recorder.record(commands: [renameItem('applied')]);

      expect(effects(), isEmpty);
    });

    test('a repeated result shows no return', () {
      final applied = renameItem('applied');
      recorder.record(commands: [applied], isReceived: false);
      change(withoutWriting);
      reject(renameItem('rejected'));
      recorder.record(
        commands: [applied],
        results: [repeatedResultOf(applied, 'applied')],
      );

      expect(effects(), isEmpty);
    });

    test('a new account does not return from the rejection of the former', () {
      change(withoutWriting);
      reject(renameItem('rejected'));
      startNewAccount();
      recorder.record(commands: [renameItem('applied')]);

      expect(effects(), isEmpty);
    });

    test('counts what a member changes while the owner may not write', () {
      recorder.begin();
      change(withoutWriting);
      recorder
        ..answerWithBoth(ben, commands: [createItem, renameItem('change')])
        ..answerWithBoth(anna, commands: [deleteItem]);
      change(fullAccountAccess);
      recorder.answerWithBoth(ben, commands: [renameItem('later')]);

      expect(effects(), [
        AccountAccessEffect.memberChangeWhileOwnerMayNotWrite,
        AccountAccessEffect.memberChangeWhileOwnerMayNotWrite,
      ]);
    });

    test('a change beside the loss of the owner does not count', () {
      recorder.begin();
      final begin = recorder.book.takeTick();
      change(withoutWriting);
      recorder.record(
        userName: ben.userName,
        commands: [renameItem('change')],
        span: EventSpan(begin, recorder.book.takeTick()),
      );

      expect(effects(), isEmpty);
    });

    test('whoever accepted the ownership is no longer a member', () {
      recorder
        ..begin()
        ..acceptOffer();
      change(withoutWriting);
      recorder.answerWithBoth(ben, commands: [renameItem('change')]);

      expect(effects(), isEmpty);
    });

    test('counts a deleted and a left list only without any right', () {
      void deleteAndLeave(String id) => recorder
        ..record(
          commands: [listCommand(id, kind: 'delete', listId: id)],
        )
        ..operate(anna, MembershipOperationKind.leave, operationId: id)
        ..operate(anna, MembershipOperationKind.leave, operationId: id);
      change(withoutWriting);
      deleteAndLeave('with other rights');
      change(withoutAny);
      deleteAndLeave('without rights');
      recorder.operate(
        anna,
        MembershipOperationKind.leave,
        operationId: 'rejected',
        rejection: 'scope-not-found',
      );

      expect(effects(), [
        AccountAccessEffect.ownListDeletedWithoutRights,
        AccountAccessEffect.listLeftWithoutRights,
      ]);
    });

    test('tells whether any account ended without a right', () {
      AccountAccessEffect end() =>
          accountAccessEffectsIn(recorder.book, recorded).last;

      expect(end(), AccountAccessEffect.endedWithAllRights);
      change(withoutSharing, person: ben);
      change(withoutWriting);
      expect(end(), AccountAccessEffect.endedWithMissingRight);
      startNewAccount();
      expect(end(), AccountAccessEffect.endedWithMissingRight);
      change(fullAccountAccess, person: ben);
      expect(end(), AccountAccessEffect.endedWithAllRights);
    });
  });
}
