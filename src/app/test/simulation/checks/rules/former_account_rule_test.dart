import 'package:flutter_test/flutter_test.dart';

import '../recorded_exchanges.dart';
import 'former_account_rule.dart';

const _scopeId = '00000000-0000-0000-0000-000000000001';

void main() {
  late ExchangeRecorder recorder;
  late FormerAccountRule rule;

  List<String> check() => rule.check(recorder.book.exchanges.last);

  setUp(() {
    recorder = ExchangeRecorder()
      ..record(
        scopes: [
          listBlock(_scopeId, records: [listRecord('old record')]),
        ],
      );
    rule = FormerAccountRule();
    check();
    rule.noteAccountEnd(defaultUserName, keptMemberIds: const {});
  });

  Matcher names(String id) => contains(
    allOf(contains('former account: device a'), contains('names $id of')),
  );

  test('check_IdsOfTheNewAccount_AreFine', () {
    recorder.record(
      commands: [listCommand('rename', kind: 'setFields', listId: 'new')],
      scopes: [
        listBlock('new', records: [listRecord('new record')]),
      ],
    );

    expect(check(), isEmpty);
  });

  test('check_IdOfTheFirstOfTwoEndedAccounts_IsReportedForEveryUser', () {
    rule.noteAccountEnd(defaultUserName, keptMemberIds: const {});
    recorder.record(
      deviceName: 'device c',
      userName: 'user 2',
      scopes: [listBlock(_scopeId)],
    );

    expect(check(), [contains('device c'), contains('device c')]);
  });

  test('check_AnswerNamesSomethingOld_IsReported', () {
    recorder.record(scopes: [listBlock(_scopeId)]);
    expect(check(), names(_scopeId));

    recorder.record(
      scopes: [
        listBlock('new', records: [listRecord('old record')]),
      ],
    );
    expect(check(), names('old record'));

    recorder.record(
      scopes: [
        listBlock(
          'new',
          deletedRecords: [
            {'dataType': 'shoppingListItem', 'id': 'old record'},
          ],
        ),
      ],
    );
    expect(check(), names('old record'));

    recorder.record(
      scopes: [
        {...listBlock('new'), 'members': listBlock(_scopeId)['members']},
      ],
    );
    expect(check(), names('member of $_scopeId'));

    recorder.record(
      removedScopes: [
        {'scopeId': _scopeId, 'removedByOwnAccount': true},
      ],
    );
    expect(check(), names(_scopeId));

    recorder.record(token: tokenOf({_scopeId: (epoch: 1, version: 1)}));
    expect(check(), names(_scopeId));
  });

  group('shared list', () {
    const recordId = 'item';
    const ownEntry = 'own entry';
    const removal = {'scopeId': _scopeId, 'removedByOwnAccount': false};
    Json renameBy(String userName) => {
      ...itemCommand('rename by $userName', kind: 'setFields'),
      'scopeId': _scopeId,
    };

    void answer(
      String userName, {
      bool isKnown = true,
      List<Json> commands = const [],
      List<Json> removedScopes = const [],
    }) => recorder.record(
      deviceName: 'device of $userName',
      userName: userName,
      commands: commands,
      removedScopes: removedScopes,
      scopes: [
        if (isKnown)
          listBlock(
            _scopeId,
            records: [listRecord(recordId)],
            members: [
              memberEntry(
                ownEntry,
                name: 'Anna',
                isOwn: userName == defaultUserName,
              ),
            ],
          ),
      ],
    );

    void share() {
      rule = FormerAccountRule();
      for (final userName in [defaultUserName, 'user 2']) {
        answer(userName);
        check();
      }
    }

    test('check_ListOfAnother_KeepsItsRecordsAndTheEntryItStillHas', () {
      share();
      rule.noteAccountEnd(
        defaultUserName,
        keptMemberIds: {
          _scopeId: {ownEntry},
        },
      );

      answer('user 2', commands: [renameBy('user 2')]);
      expect(check(), isEmpty);
    });

    test('check_EntryRemovedWithTheAccount_IsReported', () {
      share();
      rule.noteAccountEnd(defaultUserName, keptMemberIds: const {_scopeId: {}});

      answer('user 2');
      expect(check(), [contains('names $ownEntry of')]);
    });

    test('check_EndedList_IsNamedOnlyToRemoveItFromADeviceOfAMember', () {
      share();
      rule.noteAccountEnd(defaultUserName, keptMemberIds: const {});

      for (final userName in [defaultUserName, 'user 2', 'user 3']) {
        answer(
          userName,
          isKnown: false,
          commands: [renameBy(userName)],
          removedScopes: [removal],
        );
        expect(check(), userName == 'user 2' ? isEmpty : isNotEmpty);
      }
      answer('user 2');
      expect(check(), contains(contains('names $_scopeId of')));
    });
  });

  test('check_CommandForSomethingOldWithoutAnAnswer_IsReported', () {
    final command = listCommand('rename', kind: 'setFields', listId: 'new');

    recorder.record(
      commands: [
        {...command, 'scopeId': _scopeId},
      ],
      statusCode: 410,
    );
    expect(check(), names(_scopeId));

    recorder.record(
      commands: [
        {...command, 'recordId': 'old record'},
      ],
      statusCode: 410,
    );
    expect(check(), names('old record'));
  });
}
