import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../expected_rows.dart';
import '../recorded_exchanges.dart';
import 'applied_changes.dart';

const _milk = {
  'name': 'Milch',
  'quantity': 1,
  'unit': 'liter',
  'category': 'dairy',
  'language': 'de',
};

final _createList = listCommand(
  'create list',
  kind: 'create',
  fields: {'name': 'Einkauf'},
);
final _createItem = itemCommand('create item', kind: 'create', fields: _milk);
final _deleteItem = itemCommand('delete item', kind: 'delete', time: 9000);

Json _change(String id, {required int time, required Json fields}) =>
    itemCommand(id, kind: 'setFields', time: time, fields: fields);

void main() {
  late ExchangeRecorder recorder;

  setUp(() {
    recorder = ExchangeRecorder()
      ..record(scopes: [personalBlock(), listBlock('list')])
      ..record(commands: [_createList, _createItem]);
  });

  AppliedChanges recorded() {
    final changes = AppliedChanges();
    for (final exchange in recorder.book.exchanges) {
      changes.add(exchange, exchange.response!);
    }
    return changes;
  }

  void ignore(Json command) => recorder.record(
    commands: [command],
    results: [resultOf(command, 'ignored')],
  );

  DeviceSnapshot snapshotWith({
    String listId = 'list',
    String? listName = 'Einkauf',
    Json? itemFields = _milk,
    int changedAt = 2000,
  }) {
    final snapshot = emptySnapshot();
    snapshot['sync_scopes']![personalScopeId] = {
      'scopeId': personalScopeId,
      'kind': 'personal',
    };
    if (listName != null) {
      snapshot['sync_scopes']![listId] = {
        'scopeId': listId,
        'kind': 'shoppingList',
      };
      snapshot['shopping_lists']![listId] = {'id': listId, 'name': listName};
      snapshot['sync_members']!['$listId/member of $listId'] = {
        'scopeId': listId,
        'memberId': 'member of $listId',
        'name': 'Murmli',
        'role': 'owner',
        'state': 'active',
        'isOwn': true,
        'ownershipOffered': false,
      };
    }
    if (itemFields != null) {
      snapshot['shopping_list_items']!['item'] = rowOf(
        shoppingListItem,
        scopeId: listId,
        recordId: 'item',
        fields: itemFields,
        createdAt: 2000,
        changedAt: changedAt,
        changedBy: 'member of $listId',
      );
    }
    return snapshot;
  }

  List<String> checkStateOf(
    AppliedChanges changes,
    DeviceSnapshot snapshot, {
    String userName = defaultUserName,
  }) => changes.checkState('device a', snapshot, userName: userName);

  List<String> checkState(DeviceSnapshot snapshot) =>
      checkStateOf(recorded(), snapshot);

  group('records', () {
    test('checkState_ProfileNamedByAnAnswer_HasToExist', () {
      recorder.record(
        scopes: [
          personalBlock(records: [profileRecord()]),
        ],
      );
      final withProfile = snapshotWith();
      withProfile['account_profiles']![personalScopeId] = {
        'scopeId': personalScopeId,
        'displayName': 'Murmli',
        'displayNameConfirmed': false,
      };

      expect(checkState(withProfile), isEmpty);
      expect(checkState(snapshotWith()), [
        allOf(contains('account_profiles'), contains('missing on device a')),
      ]);
    });

    test('checkState_AppliedCreates_HaveToExist', () {
      expect(checkState(snapshotWith()), isEmpty);
      expect(checkState(snapshotWith(itemFields: null)), [
        allOf(contains('item'), contains('missing on device a')),
      ]);
    });

    for (final isDeletedFirst in [false, true]) {
      test('checkState_DeletedItem_HasToBeGone, deletion recorded first: '
          '$isDeletedFirst', () {
        recorder = ExchangeRecorder()
          ..record(scopes: [personalBlock(), listBlock('list')])
          ..record(commands: [_createList])
          ..record(commands: [if (isDeletedFirst) _deleteItem else _createItem])
          ..record(
            commands: [if (isDeletedFirst) _createItem else _deleteItem],
          );

        expect(checkState(snapshotWith(itemFields: null)), isEmpty);
        expect(checkState(snapshotWith()), [
          allOf(contains('item'), contains('missing on the applied changes')),
        ]);
      });
    }

    test('checkState_DeletedList_TakesItsItemsAlong', () {
      recorder.record(commands: [listCommand('delete', kind: 'delete')]);

      expect(
        checkState(snapshotWith(listName: null, itemFields: null)),
        isEmpty,
      );
      expect(checkState(snapshotWith()), hasLength(4));
    });

    test('checkState_OnlyAppliedCommands_Count', () {
      final create = {..._createItem, 'id': 'other', 'recordId': 'other item'};
      recorder.record(
        commands: [create],
        results: [resultOf(create, 'rejected', reason: 'noAccess')],
      );

      expect(checkState(snapshotWith()), isEmpty);
    });

    test('checkState_LostAnswer_Counts', () {
      recorder.record(commands: [_deleteItem], isReceived: false);

      expect(checkState(snapshotWith(itemFields: null)), isEmpty);
      expect(checkState(snapshotWith()), hasLength(1));
    });
  });

  group('server writes', () {
    final createNote = noteCommand(
      'create note',
      kind: 'create',
      fields: {'title': 'Note'},
    );

    Json change(String id, {required int time, required Json fields}) =>
        noteCommand(id, kind: 'setFields', time: time, fields: fields);

    /// The writes in their order, after or before the exchanges of the devices.
    AppliedChanges changesWith(
      List<Json> writes, {
      String status = 'applied',
      bool areWritesFirst = false,
    }) {
      final changes = AppliedChanges();
      void addWrites() {
        for (final write in writes) {
          changes.addServerWrite(
            serverWriteOf(write, status),
            userName: defaultUserName,
          );
        }
      }

      if (areWritesFirst) {
        addWrites();
      }
      for (final exchange in recorder.book.exchanges) {
        changes.add(exchange, exchange.response!);
      }
      if (!areWritesFirst) {
        addWrites();
      }
      return changes;
    }

    DeviceSnapshot snapshotWithNote({
      String title = 'Note',
      bool pinned = false,
    }) => snapshotWith()
      ..['simulation_notes']!['note'] = {
        'id': 'note',
        'scopeId': personalScopeId,
        'title': title,
        'color': null,
        'weight': null,
        'pinned': pinned,
      };

    test('checkState_PinnedBesideLosingTitle_KeepsOnlyTheTitle', () {
      recorder.record(
        commands: [
          createNote,
          change('device', time: 5000, fields: {'title': 'Device'}),
        ],
      );
      final changes = changesWith([
        change(
          'server',
          time: 4000,
          fields: {'title': 'Server', 'pinned': true},
        ),
      ]);

      expect(
        checkStateOf(changes, snapshotWithNote(title: 'Device', pinned: true)),
        isEmpty,
      );
      expect(
        checkStateOf(changes, snapshotWithNote(title: 'Server')),
        unorderedEquals([contains('note.title'), contains('note.pinned')]),
      );
    });

    test('checkState_LaterPinned_WinsWhateverItsTime', () {
      recorder.record(commands: [createNote]);
      final changes = changesWith([
        change('first', time: 5000, fields: {'pinned': true}),
        change('second', time: 4000, fields: {'pinned': false}),
      ]);

      expect(checkStateOf(changes, snapshotWithNote()), isEmpty);
      expect(checkStateOf(changes, snapshotWithNote(pinned: true)), [
        contains('note.pinned'),
      ]);
    });

    for (final areWritesFirst in [false, true]) {
      test('checkState_CreatedByTheServer_TakesTheNewerDeviceTitle, writes '
          'first: $areWritesFirst', () {
        recorder.record(
          commands: [
            change('device', time: 5000, fields: {'title': 'Device'}),
          ],
        );
        final changes = changesWith([
          createNote,
          change('server', time: 4000, fields: {'title': 'Server'}),
        ], areWritesFirst: areWritesFirst);

        expect(
          checkStateOf(changes, snapshotWithNote(title: 'Device')),
          isEmpty,
        );
        expect(checkStateOf(changes, snapshotWithNote(title: 'Server')), [
          contains('note.title'),
        ]);
      });
    }

    test('checkIgnored_DeviceCommandAfterServerWrites_NeedsTheirCause', () {
      recorder.record(commands: [createNote]);
      ignore(change('device', time: 4000, fields: {'title': 'Device'}));

      expect(
        changesWith([
          change('server', time: 5000, fields: {'title': 'Server'}),
        ]).checkIgnored(),
        isEmpty,
      );
      expect(
        changesWith([noteCommand('delete', kind: 'delete')]).checkIgnored(),
        isEmpty,
      );
      expect(
        changesWith([
          change('server', time: 3000, fields: {'title': 'Server'}),
        ]).checkIgnored(),
        hasLength(1),
      );
    });

    test('checkIgnored_ServerWrite_NeedsACauseToo', () {
      recorder.record(
        commands: [
          createNote,
          change('device', time: 4000, fields: {'title': 'Device'}),
        ],
      );
      List<String> checkIgnoredWrite(int time, Json fields) => changesWith([
        change('server', time: time, fields: fields),
      ], status: 'ignored').checkIgnored();

      expect(checkIgnoredWrite(3000, {'title': 'Server'}), isEmpty);
      expect(checkIgnoredWrite(5000, {'title': 'Server'}), [
        contains('the server write: the server ignored command server'),
      ]);
      expect(checkIgnoredWrite(3000, {'pinned': true}), hasLength(1));
      expect(
        checkIgnoredWrite(3000, {'title': 'Server', 'pinned': true}),
        hasLength(1),
      );

      recorder.record(commands: [noteCommand('delete', kind: 'delete')]);
      expect(checkIgnoredWrite(5000, {'pinned': true}), isEmpty);
    });
  });

  group('values', () {
    final older = _change('older', time: 3000, fields: {'name': 'Hafermilch'});
    final newer = _change('newer', time: 4000, fields: {'name': 'Sojamilch'});

    for (final commands in [
      [older, newer],
      [newer, older],
    ]) {
      test(
        'checkState_${commands.map((command) => command['id']).join('Before')}'
        '_NewestTimeWins',
        () {
          for (final command in commands) {
            recorder.record(commands: [command]);
          }

          expect(
            checkState(
              snapshotWith(
                itemFields: {..._milk, 'name': 'Sojamilch'},
                changedAt: 4000,
              ),
            ),
            isEmpty,
          );
          expect(
            checkState(
              snapshotWith(
                itemFields: {..._milk, 'name': 'Hafermilch'},
                changedAt: 4000,
              ),
            ),
            [
              allOf(
                contains('item.name'),
                contains('"Hafermilch"'),
                contains('"Sojamilch"'),
              ),
            ],
          );
        },
      );
    }

    test('checkState_EqualTimes_AcceptsEitherValueButNoOther', () {
      recorder
        ..record(commands: [newer])
        ..record(
          commands: [
            _change('same time', time: 4000, fields: {'name': 'Reismilch'}),
          ],
        );
      List<String> checkName(String name) => checkState(
        snapshotWith(itemFields: {..._milk, 'name': name}, changedAt: 4000),
      );

      expect(checkName('Sojamilch'), isEmpty);
      expect(checkName('Reismilch'), isEmpty);
      expect(checkName('Milch'), [contains('item.name')]);
    });

    test('checkState_EqualTimesInOneGroup_DoesNotMixTheirValues', () {
      recorder
        ..record(
          commands: [
            _change(
              'grams',
              time: 4000,
              fields: {'quantity': 500, 'unit': 'gram'},
            ),
          ],
        )
        ..record(
          commands: [
            _change(
              'liters',
              time: 4000,
              fields: {'quantity': 2, 'unit': 'liter'},
            ),
          ],
        );
      List<String> checkAmount(int quantity, String unit) => checkState(
        snapshotWith(
          itemFields: {..._milk, 'quantity': quantity, 'unit': unit},
          changedAt: 4000,
        ),
      );

      expect(checkAmount(500, 'gram'), isEmpty);
      expect(checkAmount(2, 'liter'), isEmpty);
      expect(checkAmount(500, 'liter'), isNotEmpty);
    });

    test('checkState_EqualTimesOfANoteStyle_DoesNotMixColorAndWeight', () {
      recorder.record(
        commands: [
          noteCommand('create note', kind: 'create', fields: {'title': 'Note'}),
          for (final (color, weight) in [('red', 2), (null, 99.9)])
            noteCommand(
              'style $color',
              kind: 'setFields',
              time: 4000,
              fields: {'color': color, 'weight': weight},
            ),
        ],
      );
      List<String> checkStyle(
        String? color,
        double weight, {
        bool pinned = false,
      }) => checkState(
        snapshotWith()
          ..['simulation_notes']!['note'] = {
            'id': 'note',
            'scopeId': personalScopeId,
            'title': 'Note',
            'color': color,
            'weight': weight,
            'pinned': pinned,
          },
      );

      expect(checkStyle('red', 2), isEmpty);
      expect(checkStyle(null, 99.9), isEmpty);
      expect(checkStyle('red', 99.9), isNotEmpty);
      expect(checkStyle('red', 2, pinned: true), [contains('note.pinned')]);
    });

    test('checkState_GroupNobodyWrote_KeepsItsDefault', () {
      expect(
        checkState(snapshotWith(itemFields: {..._milk, 'checked': true})),
        [contains('item.checked')],
      );
    });

    test('checkState_ChangedAt_IsTheTimeOfAnyAppliedChange', () {
      recorder
        ..record(commands: [newer])
        ..record(
          commands: [
            _change('check', time: 3000, fields: {'checked': true}),
          ],
        );
      List<String> checkChangedAt(int changedAt) => checkState(
        snapshotWith(
          itemFields: {..._milk, 'name': 'Sojamilch', 'checked': true},
          changedAt: changedAt,
        ),
      );

      expect(checkChangedAt(3000), isEmpty);
      expect(checkChangedAt(4000), isEmpty);
      expect(checkChangedAt(3500), [contains('item.changedAt')]);
    });
  });

  group('first list', () {
    Json rename(int time) => listCommand(
      'rename',
      kind: 'setFields',
      listId: 'first',
      time: time,
      fields: {'name': 'Markt'},
    );

    setUp(
      () => recorder = ExchangeRecorder()
        ..record(
          scopes: [personalBlock(), listBlock('first')],
          serverTime: 5000,
        )
        ..record(scopes: [listBlock('first')], serverTime: 9000),
    );

    List<String> checkName(String name) => checkState(
      snapshotWith(listId: 'first', listName: name, itemFields: null),
    );

    test('checkState_WithoutCommand_ExistsWithoutName', () {
      expect(checkName(''), isEmpty);
      expect(checkName('Markt'), [contains('first.name')]);
      expect(
        checkStateOf(
          AppliedChanges.copyOf(recorded()),
          snapshotWith(listId: 'first', listName: '', itemFields: null),
        ),
        isEmpty,
      );
    });

    test('checkState_RenameAfterItsFirstAnswer_Wins', () {
      recorder.record(commands: [rename(6000)]);

      expect(checkName('Markt'), isEmpty);
      expect(checkName(''), [contains('first.name')]);
    });

    test('checkState_SecondListWithoutCommand_IsUnknown', () {
      recorder.record(scopes: [listBlock('second')]);

      expect(
        checkState(
          snapshotWith(listId: 'second', listName: '', itemFields: null),
        ),
        contains(
          allOf(
            contains('shopping_lists second'),
            contains('missing on the applied changes'),
          ),
        ),
      );
    });

    test('checkState_AfterAnEarlierCheck_StillKnowsNoSecondList', () {
      recorder.record(scopes: [listBlock('second')]);
      final changes = recorded()..checkIgnored();

      expect(
        checkStateOf(
          changes,
          snapshotWith(listId: 'first', listName: '', itemFields: null),
        ),
        isEmpty,
      );
    });

    test('checkIgnored_RenameOlderThanItsCreation_IsJustified', () {
      ignore(rename(4999));

      expect(recorded().checkIgnored(), isEmpty);
    });

    for (final time in [5000, 5001]) {
      test('checkIgnored_RenameAt_${time}_NotOlderThanItsCreation_'
          'IsReported', () {
        ignore(rename(time));

        expect(recorded().checkIgnored(), [contains('command rename')]);
      });
    }
  });

  group('ignored', () {
    final rename = _change('rename', time: 3000, fields: {'name': 'Sojamilch'});

    void expectReported(Json command) => expect(recorded().checkIgnored(), [
      allOf(
        contains('device a'),
        contains('command ${command['id']}'),
        contains('should have won'),
      ),
    ]);

    test('checkIgnored_WithoutNewerChange_IsReported', () {
      ignore(rename);

      expectReported(rename);
    });

    test('checkIgnored_NewerChangeRecordedLater_IsJustified', () {
      ignore(rename);
      recorder.record(
        commands: [
          _change('newer', time: 3001, fields: {'name': 'Hafermilch'}),
        ],
      );

      expect(recorded().checkIgnored(), isEmpty);
    });

    test('checkIgnored_ChangeOfEqualTime_IsReported', () {
      ignore(rename);
      recorder.record(
        commands: [
          _change('same time', time: 3000, fields: {'name': 'Hafermilch'}),
        ],
      );

      expectReported(rename);
    });

    test('checkIgnored_OneGroupWithoutNewerChange_IsReported', () {
      final both = _change(
        'both',
        time: 3000,
        fields: {'name': 'Sojamilch', 'checked': true},
      );
      ignore(both);
      recorder.record(
        commands: [
          _change('newer', time: 4000, fields: {'name': 'Hafermilch'}),
        ],
      );

      expectReported(both);
    });

    test('checkIgnored_DeletionRecordedLater_IsJustified', () {
      ignore(rename);
      recorder.record(commands: [_deleteItem]);

      expect(recorded().checkIgnored(), isEmpty);
    });

    test('checkIgnored_TargetThatNeverExisted_IsJustified', () {
      ignore({...rename, 'recordId': 'unknown'});

      expect(recorded().checkIgnored(), isEmpty);
    });

    test('checkIgnored_CreateOfARecordThatNeverExisted_IsReported', () {
      final create = {..._createItem, 'id': 'create', 'recordId': 'unknown'};
      ignore(create);

      expectReported(create);
    });

    test('checkIgnored_DeletionOfAnExistingRecord_IsReported', () {
      ignore(_deleteItem);

      expectReported(_deleteItem);
    });
  });

  group('restoredTo', () {
    final rename = _change('rename', time: 3000, fields: {'name': 'Sojamilch'});

    void addExchange(AppliedChanges changes) {
      final exchange = recorder.book.exchanges.last;
      changes.add(exchange, exchange.response!);
    }

    /// The server went back to before it knew the item.
    AppliedChanges restoredWithoutItem() {
      final formerChanges = recorded();
      recorder = ExchangeRecorder()
        ..record(scopes: [personalBlock(), listBlock('list')])
        ..record(commands: [_createList]);
      return formerChanges.restoredTo(recorded());
    }

    void recreateItem(AppliedChanges changes) {
      recorder.record(commands: [_createItem]);
      addExchange(changes);
    }

    for (final command in [rename, _deleteItem]) {
      test('checkIgnored_${command['kind']}OnALostRecord_IsJustifiedUntil'
          'ItsRecreationIsForgotten', () {
        final changes = restoredWithoutItem();
        ignore(command);
        addExchange(changes);
        recreateItem(changes);
        changes
          ..addServerWrite(
            serverWriteOf(command, 'ignored'),
            userName: defaultUserName,
          )
          ..forgetRecreatedRecords();

        expect(changes.checkIgnored(), isEmpty);

        final laterCommand = {...command, 'id': 'later command'};
        changes.addServerWrite(
          serverWriteOf(laterCommand, 'ignored'),
          userName: defaultUserName,
        );

        expect(changes.checkIgnored(), [contains('later command')]);
      });

      test('checkIgnored_Repeated_${command['kind']}_OnALostRecord_'
          'StaysJustifiedAfterItsRecreationIsForgotten', () {
        final changes = restoredWithoutItem();
        ignore(command);
        addExchange(changes);
        recreateItem(changes);
        changes.forgetRecreatedRecords();
        recorder.record(
          commands: [command],
          results: [repeatedResultOf(command, 'ignored')],
        );
        addExchange(changes);

        expect(changes.checkIgnored(), isEmpty);
      });
    }

    test('checkIgnored_RecordDeletedBeforeTheRestore_IsLostToo', () {
      recorder.record(commands: [_deleteItem]);
      final changes = restoredWithoutItem();
      ignore(rename);
      addExchange(changes);
      recreateItem(changes);

      expect(changes.checkIgnored(), isEmpty);
    });

    test('checkIgnored_CreateOfALostRecord_IsReported', () {
      final changes = restoredWithoutItem();
      ignore(_createItem);
      addExchange(changes);

      expect(changes.checkIgnored(), [contains('create item')]);
    });

    test('checkIgnored_RecordOfTheSnapshot_IsReported', () {
      final changes = recorded().restoredTo(recorded());
      ignore(rename);
      addExchange(changes);
      changes.addServerWrite(
        serverWriteOf(rename, 'ignored'),
        userName: defaultUserName,
      );

      expect(changes.checkIgnored(), hasLength(2));
    });

    test('checkIgnored_FirstListOfTheSnapshot_IsReported', () {
      recorder = ExchangeRecorder()..record(scopes: [listBlock('first')]);
      final snapshot = recorded();
      final formerChanges = recorded()..checkIgnored();
      final changes = formerChanges.restoredTo(snapshot);
      ignore(
        listCommand(
          'rename',
          kind: 'setFields',
          listId: 'first',
          fields: {'name': 'Markt'},
        ),
      );
      addExchange(changes);

      expect(changes.checkIgnored(), [contains('command rename')]);
    });
  });

  group('copyOf', () {
    test('checkState_LaterChanges_LeaveTheOtherAsItIs', () {
      final changes = recorded();
      final copy = AppliedChanges.copyOf(changes);
      recorder
        ..record(
          commands: [
            _change('rename', time: 3000, fields: {'name': 'Sojamilch'}),
          ],
        )
        ..record(commands: [_deleteItem])
        ..record(commands: [listCommand('delete list', kind: 'delete')]);
      for (final exchange in recorder.book.exchanges.skip(2)) {
        changes.add(exchange, exchange.response!);
      }

      expect(checkStateOf(changes, snapshotWith()), isNotEmpty);
      expect(checkStateOf(copy, snapshotWith()), isEmpty);
    });

    test('checkIgnored_LaterCommands_LeaveTheOtherAsItIs', () {
      final changes = recorded();
      final copy = AppliedChanges.copyOf(changes);
      ignore(_change('rename', time: 3000, fields: {'name': 'Sojamilch'}));
      final exchange = recorder.book.exchanges.last;
      changes.add(exchange, exchange.response!);

      expect(changes.checkIgnored(), hasLength(1));
      expect(copy.checkIgnored(), isEmpty);
      expect(AppliedChanges.copyOf(changes).checkIgnored(), hasLength(1));
    });
  });

  group('several users', () {
    DeviceSnapshot firstListOf(String user) {
      final personalId = 'personal scope of $user';
      final snapshot = snapshotWith(
        listId: 'list of $user',
        listName: '',
        itemFields: null,
      );
      snapshot['sync_scopes']!
        ..remove(personalScopeId)
        ..[personalId] = {'scopeId': personalId, 'kind': 'personal'};
      snapshot['account_profiles']![personalId] = {
        'scopeId': personalId,
        'displayName': 'Murmli',
        'displayNameConfirmed': false,
      };
      return snapshot;
    }

    void recordAccount(String user, {String? userName}) {
      final personalId = 'personal scope of $user';
      recorder.record(
        deviceName: 'device of $user',
        userName: userName ?? user,
        scopes: [
          personalBlock(
            scopeId: personalId,
            records: [profileRecord(recordId: personalId)],
          ),
          listBlock('list of $user'),
        ],
      );
    }

    List<String> addLast(AppliedChanges changes) {
      final exchange = recorder.book.exchanges.last;
      return changes.add(exchange, exchange.response!);
    }

    setUp(() {
      recorder = ExchangeRecorder();
      recordAccount('user 1');
      recordAccount('user 2');
    });

    test('checkState_EachUser_SeesOnlyTheOwnScopes', () {
      final changes = recorded();

      for (final user in ['user 1', 'user 2']) {
        expect(
          checkStateOf(changes, firstListOf(user), userName: user),
          isEmpty,
        );
      }
      expect(
        checkStateOf(changes, firstListOf('user 1'), userName: 'user 2'),
        contains(contains('shopping_lists list of user 1')),
      );
    });

    final rename = listCommand(
      'rename',
      kind: 'setFields',
      listId: 'list of user 1',
    );
    final reportsAccess = [
      'access: device c of user 2 has access to the scope list of user 1 of '
          'user 1',
    ];

    test('add_AnswerNamesAScopeOfAnotherUser_IsReported', () {
      final changes = recorded();

      recorder.record(
        deviceName: 'device c',
        userName: 'user 2',
        scopes: [listBlock('list of user 1')],
      );
      expect(addLast(changes), reportsAccess);

      recorder.record(
        deviceName: 'device c',
        userName: 'user 2',
        removedScopes: [
          {'scopeId': 'list of user 1', 'removedByOwnAccount': false},
        ],
      );
      expect(addLast(changes), reportsAccess);
    });

    for (final status in ['applied', 'ignored']) {
      test('add_Command_${status}_InAScopeOfAnotherUser_IsReported', () {
        final changes = recorded();
        recorder.record(
          deviceName: 'device c',
          userName: 'user 2',
          commands: [rename],
          results: [resultOf(rename, status)],
        );

        expect(addLast(changes), reportsAccess);
        expect(
          changes.addServerWrite(
            serverWriteOf(rename, status),
            userName: 'user 2',
          ),
          [startsWith('access: the server write of user 2')],
        );
      });
    }

    test('add_RejectedCommandInAScopeOfAnotherUser_IsFine', () {
      final changes = recorded();
      recorder.record(
        userName: 'user 2',
        commands: [rename],
        results: [resultOf(rename, 'rejected', reason: 'noAccess')],
      );

      expect(addLast(changes), isEmpty);
    });

    test('endAccount_NextAccount_GetsItsOwnScopesAndLeavesTheOthers', () {
      final changes = recorded()
        ..checkIgnored()
        ..endAccount('user 1');
      expect(
        checkStateOf(changes, emptySnapshot(), userName: 'user 1'),
        isEmpty,
      );

      recordAccount('next account', userName: 'user 1');
      expect(addLast(changes), isEmpty);

      expect(
        checkStateOf(changes, firstListOf('next account'), userName: 'user 1'),
        isEmpty,
      );
      expect(
        checkStateOf(changes, firstListOf('user 2'), userName: 'user 2'),
        isEmpty,
      );
    });

    test('endAccount_IgnoredCommands_AreDroppedOnlyForItsUser', () {
      for (final user in ['user 1', 'user 2']) {
        final command = listCommand(
          'rename of $user',
          kind: 'setFields',
          listId: 'list of $user',
          fields: {'name': 'Markt'},
        );
        recorder.record(
          userName: user,
          commands: [command],
          results: [resultOf(command, 'ignored')],
        );
      }
      final changes = recorded()..endAccount('user 1');

      expect(changes.checkIgnored(), [contains('rename of user 2')]);
    });
  });
}
