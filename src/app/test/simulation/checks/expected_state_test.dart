import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../device/device_snapshot.dart';
import 'expected_state.dart';
import 'recorded_exchanges.dart';

const _tables = {
  'shoppingList': 'shopping_lists',
  'shoppingListItem': 'shopping_list_items',
  'shoppingCategoryOrder': 'shopping_category_orders',
  'accountSettings': 'account_settings',
};

const _caseDirectories = [
  '../sync-cases/shopping',
  '../sync-cases/shopping-ai',
  '../sync-cases/account/settings',
];

const _milk = {
  'name': 'Milch',
  'quantity': 1,
  'unit': 'liter',
  'category': 'dairy',
  'language': 'de',
};

List<Json> _readCases() {
  final files = [
    for (final directory in _caseDirectories.map(Directory.new))
      for (final entity in directory.listSync(recursive: true))
        if (entity is File &&
            entity.path.endsWith('.json') &&
            entity.uri.pathSegments.last != 'catalog.json')
          entity,
  ]..sort((first, second) => first.path.compareTo(second.path));
  return [
    for (final file in files) jsonDecode(file.readAsStringSync()) as Json,
  ];
}

List<Json> _objectsOf(Object? entries) =>
    (entries! as List<Object?>).cast<Json>();

String _resolve(Object? name) =>
    name == r'$personal' ? personalScopeId : name! as String;

void main() {
  late ExchangeRecorder recorder;

  setUp(() => recorder = ExchangeRecorder());

  DeviceSnapshot expectedSnapshot() {
    final state = ExpectedState(accountAccess: recorder.book.accountAccess);
    recorder.book.exchanges.forEach(state.apply);
    return state.snapshot(defaultUserName);
  }

  Json? itemRow() => expectedSnapshot()['shopping_list_items']!['item'];

  void recordItem({int time = 2000}) => recorder.record(
    commands: [
      listCommand('create list', kind: 'create', fields: {'name': 'Einkauf'}),
      itemCommand('create item', kind: 'create', time: time, fields: _milk),
    ],
    scopes: [personalBlock(), listBlock('list')],
  );

  Matcher failsWith(String text) => throwsA(
    isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      contains(text),
    ),
  );

  group('shared sync cases', () {
    test('the cases are found', () => expect(_readCases(), isNotEmpty));

    for (final syncCase in _readCases()) {
      final race = _objectsOf(syncCase['race']);
      for (final ordered in [race, race.reversed.toList()]) {
        final order = ordered.map((command) => command['label']).join('>');
        test('${syncCase['id']}, $order', () {
          final expectations = {
            ...syncCase['expect']! as Json,
            ...?(syncCase['expectByOrder'] as Json?)?[order] as Json?,
          };
          final results = expectations['results']! as Json;
          recorder.record(scopes: [personalBlock()]);
          for (final (index, step) in [
            ..._objectsOf(syncCase['given']),
            ...ordered,
          ].indexed) {
            final command = {
              'id': 'command $index',
              'kind': step['kind'],
              'scopeId': _resolve(step['scope']),
              'dataType': step['dataType'],
              'recordId': _resolve(step['record']),
              'time': 1000000 + (step['at']! as int),
              'fields': ?step['fields'],
            };
            final result = results[step['label']] as Json?;
            final createsList =
                step['kind'] == 'create' && step['dataType'] == 'shoppingList';
            recorder.record(
              deviceName: step['device']! as String,
              commands: [command],
              results: [
                {'status': 'applied', ...?result, 'commandId': command['id']},
              ],
              scopes: [if (createsList) listBlock(_resolve(step['scope']))],
            );
          }

          final snapshot = expectedSnapshot();

          for (final record in _objectsOf(expectations['records'])) {
            final row =
                snapshot[_tables[record['dataType']]]![_resolve(
                  record['record'],
                )];
            for (final MapEntry(:key, :value)
                in (record['fields']! as Json).entries) {
              expect(row?[key], value, reason: '$key of ${record['record']}');
            }
          }
          for (final record in _objectsOf(expectations['absent'])) {
            expect(
              snapshot[_tables[record['dataType']]],
              isNot(contains(_resolve(record['record']))),
            );
          }
        });
      }
    }
  });

  test('apply_CreatedItem_CarriesTimesDefaultsAndOwnMember', () {
    recordItem();

    expect(itemRow(), {
      'id': 'item',
      'scopeId': 'list',
      'name': 'Milch',
      'quantity': 1.0,
      'unit': 'liter',
      'category': 'dairy',
      'checked': false,
      'aiPending': false,
      'language': 'de',
      'createdAt': 2000,
      'changedAt': 2000,
      'changedBy': 'member of list',
    });
  });

  test('apply_OlderRenameAfterNewer_KeepsNewerName', () {
    recordItem();
    recorder.record(
      commands: [
        itemCommand(
          'newer',
          kind: 'setFields',
          time: 4000,
          fields: {'name': 'Sojamilch'},
        ),
        itemCommand(
          'older',
          kind: 'setFields',
          time: 3000,
          fields: {'name': 'Hafermilch', 'checked': true},
        ),
      ],
    );

    expect(itemRow(), containsPair('name', 'Sojamilch'));
    expect(itemRow(), containsPair('checked', true));
    expect(itemRow(), containsPair('changedAt', 3000));
  });

  test('apply_EqualTimeInOneGroup_LaterProcessedWins', () {
    recordItem();
    recorder.record(
      commands: [
        for (final name in ['Sojamilch', 'Hafermilch'])
          itemCommand(
            name,
            kind: 'setFields',
            time: 3000,
            fields: {'name': name},
          ),
      ],
    );

    expect(itemRow(), containsPair('name', 'Hafermilch'));
  });

  test('apply_CommandWinsNameAndLosesAmount_TakesOnlyName', () {
    recordItem();
    recorder.record(
      commands: [
        itemCommand(
          'amount',
          kind: 'setFields',
          time: 4000,
          fields: {'quantity': 2, 'unit': null},
        ),
        itemCommand(
          'both',
          kind: 'setFields',
          time: 3000,
          fields: {'name': 'Sojamilch', 'quantity': 3, 'unit': 'gram'},
        ),
      ],
    );

    expect(itemRow(), containsPair('name', 'Sojamilch'));
    expect(itemRow(), containsPair('quantity', 2.0));
    expect(itemRow(), containsPair('unit', null));
  });

  group('account profile', () {
    test('apply_ProfileInPersonalScope_KeepsTheOneNamedFirst', () {
      for (final displayName in ['Murmli', 'Changed']) {
        recorder.record(
          scopes: [
            personalBlock(records: [profileRecord(displayName: displayName)]),
          ],
        );
      }

      expect(expectedSnapshot()['account_profiles'], {
        personalScopeId: {
          'scopeId': personalScopeId,
          'displayName': 'Murmli',
          'displayNameConfirmed': false,
        },
      });
    });

    test('apply_ProfileInList_Fails', () {
      recordItem();
      recorder.record(
        scopes: [
          listBlock('list', records: [profileRecord(recordId: 'list')]),
        ],
      );

      expect(
        expectedSnapshot,
        failsWith('names the unknown record accountProfile list'),
      );
    });
  });

  group('account status', () {
    Json? row() => expectedSnapshot()['account_statuses']![personalScopeId];

    test('snapshot_AccountNeverChanged_ExpectsEveryRight', () {
      recorder.record(scopes: [personalBlock(access: null)]);

      expect(row(), statusRow());
    });

    test('snapshot_ChangedRights_ExpectsTheOnesSetLast', () {
      recorder.record(scopes: [personalBlock()]);
      for (final access in [withoutWriting, withoutSharing]) {
        recorder
          ..changeAccess(access)
          ..record(scopes: [personalBlock(access: access)]);
      }
      recorder.changeAccess(withoutTakingOver);

      expect(row(), statusRow(access: withoutTakingOver));
    });

    for (final (description, status) in [
      ('OtherRight', statusRecord(access: withoutWriting)),
      (
        'OtherReason',
        {
          ...statusRecord(),
          'fields': {...statusRecord()['fields']! as Json, 'reason': 'other'},
        },
      ),
      (
        'RefundLocked',
        {
          ...statusRecord(),
          'fields': {
            ...statusRecord()['fields']! as Json,
            'refundLocked': true,
          },
        },
      ),
    ]) {
      test('apply_StatusWith${description}_Fails', () {
        recorder.record(
          scopes: [
            personalBlock(access: null, records: [status]),
          ],
        );

        expect(
          expectedSnapshot,
          failsWith('names another account status of user 1 than the set one'),
        );
      });
    }

    test('apply_StatusInList_Fails', () {
      recordItem();
      recorder.record(
        scopes: [
          listBlock('list', records: [statusRecord(recordId: 'list')]),
        ],
      );

      expect(
        expectedSnapshot,
        failsWith('names the unknown record accountStatus list'),
      );
    });
  });

  group('notes', () {
    Json? noteRow() => expectedSnapshot()['simulation_notes']!['note'];

    Json style(String id, {required int time, String? title}) => noteCommand(
      id,
      kind: 'setFields',
      time: time,
      fields: {'title': ?title, 'color': null, 'weight': 99.9},
    );

    void recordNote({Json style = const {}, int time = 2000}) =>
        recorder.record(
          commands: [
            noteCommand(
              'create note',
              kind: 'create',
              time: time,
              fields: {'title': 'Note', ...style},
            ),
          ],
          scopes: [personalBlock()],
        );

    setUp(() => recorder.record(scopes: [personalBlock()]));

    test('apply_CreatedNote_CarriesDefaults', () {
      recordNote();

      expect(noteRow(), {
        'id': 'note',
        'scopeId': personalScopeId,
        'title': 'Note',
        'color': null,
        'weight': null,
        'pinned': false,
      });
    });

    test('apply_OlderStyle_LosesColorAndWeightButNotTitle', () {
      recordNote();
      recorder.record(
        commands: [
          noteCommand(
            'newer',
            kind: 'setFields',
            time: 4000,
            fields: {'color': 'red', 'weight': 2},
          ),
          style('older', time: 3000, title: 'New'),
        ],
      );

      expect(noteRow(), containsPair('title', 'New'));
      expect(noteRow(), containsPair('color', 'red'));
      expect(noteRow(), containsPair('weight', 2.0));
    });

    test('apply_NewerStyle_WinsColorAndWeight', () {
      recordNote(style: {'color': 'red', 'weight': 2});
      recorder.record(commands: [style('newer', time: 3000)]);

      expect(noteRow(), containsPair('color', null));
      expect(noteRow(), containsPair('weight', 99.9));
    });

    test('apply_StyleMissingInCreate_LosesToOlderStyle', () {
      recordNote(time: 5000);
      recorder.record(commands: [style('older', time: 3000)]);

      expect(noteRow(), containsPair('weight', 99.9));
    });

    group('server writes', () {
      late ExpectedState state;

      setUp(() {
        recordNote(style: {'color': 'red', 'weight': 2});
        state = ExpectedState();
        recorder.book.exchanges.forEach(state.apply);
      });

      void apply(Json command) {
        recorder.record(commands: [command]);
        state.apply(recorder.book.exchanges.last);
      }

      void write(Json command, {String status = 'applied'}) =>
          state.applyServerWrite(
            serverWriteOf(command, status),
            userName: defaultUserName,
          );

      Json change(String id, {required int time, required Json fields}) =>
          noteCommand(id, kind: 'setFields', time: time, fields: fields);

      Json? noteRow() =>
          state.snapshot(defaultUserName)['simulation_notes']!['note'];

      test('applyServerWrite_PinnedBesideLosingTitle_KeepsOnlyTheTitle', () {
        apply(change('device', time: 5000, fields: {'title': 'Device'}));
        write(
          change(
            'server',
            time: 4000,
            fields: {'title': 'Server', 'pinned': true},
          ),
        );

        expect(noteRow(), containsPair('title', 'Device'));
        expect(noteRow(), containsPair('pinned', true));
      });

      test('applyServerWrite_LaterPinned_WinsWhateverItsTime', () {
        write(change('first', time: 5000, fields: {'pinned': true}));
        write(change('second', time: 4000, fields: {'pinned': false}));

        expect(noteRow(), containsPair('pinned', false));
      });

      test('apply_OlderDeviceTitle_LosesToTheServer', () {
        write(change('server', time: 5000, fields: {'title': 'Server'}));
        apply(change('device', time: 4000, fields: {'title': 'Device'}));

        expect(noteRow(), containsPair('title', 'Server'));
      });

      test('applyServerWrite_Create_MakesTheNoteKnownToAnswers', () {
        write({
          ...noteCommand(
            'create',
            kind: 'create',
            fields: {'title': 'Server', 'color': null, 'weight': 2},
          ),
          'recordId': 'server note',
        });
        recorder.record(
          scopes: [
            personalBlock(
              records: [
                {
                  'dataType': 'testNote',
                  'id': 'server note',
                  'fields': <String, Object?>{},
                },
              ],
            ),
          ],
        );
        state.apply(recorder.book.exchanges.last);

        expect(
          state.snapshot(defaultUserName)['simulation_notes']!['server note'],
          {
            'id': 'server note',
            'scopeId': personalScopeId,
            'title': 'Server',
            'color': null,
            'weight': 2.0,
            'pinned': false,
          },
        );
      });

      test('apply_DeviceChangeAfterServerDelete_NoteStaysGone', () {
        write(noteCommand('delete', kind: 'delete', time: 1000));
        final change = style('device', time: 9000);
        recorder.record(
          commands: [change],
          results: [resultOf(change, 'ignored')],
        );
        state.apply(recorder.book.exchanges.last);

        expect(noteRow(), isNull);
      });

      test('applyServerWrite_IgnoredWithoutCause_Fails', () {
        expect(
          () => write(
            change('title', time: 3000, fields: {'title': 'Server'}),
            status: 'ignored',
          ),
          failsWith('the server write: the server ignored command title'),
        );
        expect(
          () => write(
            change('pinned', time: 1000, fields: {'pinned': true}),
            status: 'ignored',
          ),
          failsWith('ignored command pinned'),
        );
      });

      test('applyServerWrite_IgnoredWithCause_Passes', () {
        write(
          change('older', time: 1000, fields: {'title': 'Server'}),
          status: 'ignored',
        );
        write(noteCommand('delete', kind: 'delete'));
        write(
          change('pinned', time: 3000, fields: {'pinned': true}),
          status: 'ignored',
        );

        expect(noteRow(), isNull);
      });
    });

    test('apply_IgnoredStyle_FailsUnlessItsGroupIsNewer', () {
      recordNote(style: {'color': 'red', 'weight': 2});
      void recordIgnoredStyle(String id, {required int time}) {
        final command = style(id, time: time);
        recorder.record(
          commands: [command],
          results: [resultOf(command, 'ignored')],
        );
      }

      recordIgnoredStyle('justified', time: 1000);
      expect(noteRow(), containsPair('color', 'red'));

      recordIgnoredStyle('unjustified', time: 3000);
      expect(expectedSnapshot, failsWith('ignored command unjustified'));
    });
  });

  test('apply_GroupMissingInCreate_LosesToOlderChange', () {
    recordItem(time: 5000);
    recorder.record(
      commands: [
        itemCommand(
          'check',
          kind: 'setFields',
          time: 3000,
          fields: {'checked': true, 'name': 'Sojamilch'},
        ),
      ],
    );

    expect(itemRow(), containsPair('checked', true));
    expect(itemRow(), containsPair('name', 'Milch'));
  });

  test('apply_ChangeAndCreateAfterDeletion_ItemStaysGone', () {
    recordItem();
    recorder.record(
      commands: [
        itemCommand('delete', kind: 'delete', time: 2500),
        itemCommand(
          'rename',
          kind: 'setFields',
          time: 3000,
          fields: {'name': 'Sojamilch'},
        ),
        itemCommand('recreate', kind: 'create', time: 4000, fields: _milk),
      ],
    );

    expect(itemRow(), isNull);
  });

  test('apply_RepeatedCommand_CountsOnce', () {
    recordItem();
    final rename = itemCommand(
      'rename',
      kind: 'setFields',
      time: 3000,
      fields: {'name': 'Sojamilch'},
    );
    recorder
      ..record(commands: [rename])
      ..record(
        commands: [
          itemCommand(
            'rename again',
            kind: 'setFields',
            time: 3000,
            fields: {'name': 'Hafermilch'},
          ),
        ],
      )
      ..record(
        commands: [rename],
        results: [repeatedResultOf(rename, 'applied')],
      );

    expect(itemRow(), containsPair('name', 'Hafermilch'));
  });

  test('apply_RejectedRename_KeepsName', () {
    recordItem();
    final rename = itemCommand(
      'rename',
      kind: 'setFields',
      time: 3000,
      fields: {'name': 'Sojamilch'},
    );
    recorder.record(
      commands: [rename],
      results: [resultOf(rename, 'rejected', reason: 'invalid')],
    );

    expect(itemRow(), containsPair('name', 'Milch'));
  });

  group('ignored commands', () {
    void recordIgnored(List<Json> commands) => recorder.record(
      commands: commands,
      results: [for (final command in commands) resultOf(command, 'ignored')],
    );

    for (final (description, time) in [('Newer', 2001), ('EquallyNew', 2000)]) {
      test('apply_Ignored${description}Rename_Fails', () {
        recordItem();
        recordIgnored([
          itemCommand(
            'rename',
            kind: 'setFields',
            time: time,
            fields: {'name': 'Sojamilch'},
          ),
        ]);

        expect(
          expectedSnapshot,
          failsWith(
            'device a: the server ignored command rename '
            '(setFields shoppingListItem item)',
          ),
        );
      });
    }

    test('apply_IgnoredOlderRename_KeepsName', () {
      recordItem();
      recordIgnored([
        itemCommand(
          'rename',
          kind: 'setFields',
          time: 1999,
          fields: {'name': 'Sojamilch'},
        ),
      ]);

      expect(itemRow(), containsPair('name', 'Milch'));
    });

    test('apply_IgnoredRenameWithOneWinningGroup_Fails', () {
      recordItem();
      recorder.record(
        commands: [
          itemCommand(
            'amount',
            kind: 'setFields',
            time: 4000,
            fields: {'quantity': 2, 'unit': null},
          ),
        ],
      );
      recordIgnored([
        itemCommand(
          'both',
          kind: 'setFields',
          time: 3000,
          fields: {'name': 'Sojamilch', 'quantity': 3, 'unit': 'gram'},
        ),
      ]);

      expect(expectedSnapshot, failsWith('ignored command both'));
    });

    test('apply_IgnoredDeleteOfExistingItem_Fails', () {
      recordItem();
      recordIgnored([itemCommand('delete', kind: 'delete')]);

      expect(expectedSnapshot, failsWith('ignored command delete'));
    });

    test('apply_IgnoredCreateOfNewItem_Fails', () {
      recorder.record(
        commands: [
          listCommand(
            'create list',
            kind: 'create',
            fields: {'name': 'Einkauf'},
          ),
        ],
      );
      recordIgnored([
        itemCommand('create item', kind: 'create', fields: _milk),
      ]);

      expect(expectedSnapshot, failsWith('ignored command create item'));
    });

    test('apply_IgnoredChangesToDeletedItem_ItemStaysGone', () {
      recordItem();
      recorder.record(
        commands: [itemCommand('delete', kind: 'delete', time: 2500)],
      );
      recordIgnored([
        itemCommand(
          'rename',
          kind: 'setFields',
          time: 3000,
          fields: {'name': 'Sojamilch'},
        ),
        itemCommand('recreate', kind: 'create', time: 4000, fields: _milk),
        itemCommand('delete again', kind: 'delete', time: 5000),
      ]);

      expect(itemRow(), isNull);
    });
  });

  test('apply_DeletedList_RemovesScopeMembersAndItems', () {
    recordItem();
    recorder.record(commands: [listCommand('delete', kind: 'delete')]);

    final snapshot = expectedSnapshot();

    expect(snapshot['shopping_lists'], isEmpty);
    expect(snapshot['shopping_list_items'], isEmpty);
    expect(snapshot['sync_members'], isEmpty);
    expect(snapshot['sync_scopes']!.keys, [personalScopeId]);
  });

  test('apply_FirstListOfAccount_AppearsWithoutCommand', () {
    recorder.record(
      scopes: [
        personalBlock(),
        listBlock('first list', records: [listRecord('first list')]),
      ],
    );

    expect(expectedSnapshot()['shopping_lists'], {
      'first list': {'id': 'first list', 'name': ''},
    });
  });

  group('ignored rename of the first list', () {
    void recordIgnoredRename({required int time}) {
      final rename = listCommand(
        'rename',
        kind: 'setFields',
        listId: 'first list',
        time: time,
        fields: {'name': 'Einkauf'},
      );
      recorder
        ..record(
          serverTime: 2000,
          scopes: [
            personalBlock(),
            listBlock('first list', records: [listRecord('first list')]),
          ],
        )
        ..record(
          serverTime: 3000,
          commands: [rename],
          results: [resultOf(rename, 'ignored')],
        );
    }

    test('apply_OlderThanCreation_KeepsEmptyName', () {
      recordIgnoredRename(time: 1999);

      expect(expectedSnapshot()['shopping_lists'], {
        'first list': {'id': 'first list', 'name': ''},
      });
    });

    test('apply_AsOldAsCreation_Fails', () {
      recordIgnoredRename(time: 2000);

      expect(expectedSnapshot, failsWith('ignored command rename'));
    });
  });

  test('apply_SecondScopeWithoutCommand_Fails', () {
    recorder.record(
      scopes: [
        personalBlock(),
        for (final listId in ['first list', 'unknown list'])
          listBlock(listId, records: [listRecord(listId)]),
      ],
    );

    expect(expectedSnapshot, failsWith('unknown list'));
  });

  test('apply_NamedListWithoutCommand_Fails', () {
    recorder.record(
      scopes: [
        listBlock('named', records: [listRecord('named', name: 'Markt')]),
      ],
    );

    expect(expectedSnapshot, failsWith('named'));
  });

  test('apply_UnknownRecordInKnownScope_Fails', () {
    recordItem();
    recorder.record(
      scopes: [
        listBlock(
          'list',
          records: [
            {
              'dataType': 'shoppingListItem',
              'id': 'unknown item',
              'fields': _milk,
            },
          ],
        ),
      ],
    );

    expect(expectedSnapshot, failsWith('unknown item'));
  });

  test('apply_BlocksWithDifferentMembers_Fails', () {
    recordItem();
    recorder.record(scopes: [listBlock('list', memberName: 'Anna')]);

    expect(expectedSnapshot, failsWith('members'));
  });

  test('apply_RecordWithServerMarker_MakesNoDifference', () {
    recordItem();
    final before = expectedSnapshot();
    recorder.record(
      scopes: [
        listBlock(
          'list',
          records: [
            {
              'dataType': 'shoppingListItem',
              'id': 'item',
              'fields': {..._milk, 'aiPending': true},
            },
          ],
        ),
      ],
    );

    expect(expectedSnapshot(), before);
  });

  test('copyOf_LaterChanges_LeaveTheOtherStateAsItIs', () {
    recordItem();
    final state = ExpectedState();
    recorder.book.exchanges.forEach(state.apply);
    final before = state.snapshot(defaultUserName);
    final copy = ExpectedState.copyOf(state);

    recorder.record(
      commands: [
        itemCommand(
          'rename',
          kind: 'setFields',
          time: 5000,
          fields: {'name': 'Brot'},
        ),
        listCommand(
          'create other',
          kind: 'create',
          listId: 'other',
          fields: {'name': 'Markt'},
        ),
        listCommand('delete list', kind: 'delete'),
      ],
    );
    state.apply(recorder.book.exchanges.last);

    expect(state.snapshot(defaultUserName), isNot(before));
    expect(copy.snapshot(defaultUserName), before);
  });

  test('copyOf_DiscardedChanges_ApplyAnew', () {
    recordItem();
    final state = ExpectedState();
    recorder.book.exchanges.forEach(state.apply);
    final copy = ExpectedState.copyOf(state);
    recorder.record(
      commands: [
        itemCommand(
          'rename',
          kind: 'setFields',
          time: 5000,
          fields: {'name': 'Brot'},
        ),
      ],
    );
    final rename = recorder.book.exchanges.last;
    state.apply(rename);

    copy.apply(rename);

    expect(copy.snapshot(defaultUserName), state.snapshot(defaultUserName));
  });

  test('copyOf_DeletionTimesAndProcessedCommands_AreKept', () {
    recordItem();
    recorder.record(
      commands: [
        itemCommand(
          'newer rename',
          kind: 'setFields',
          time: 9000,
          fields: {'name': 'Brot'},
        ),
        noteCommand('create note', kind: 'create', fields: {'title': 'Note'}),
        noteCommand('delete note', kind: 'delete'),
      ],
    );
    final state = ExpectedState();
    recorder.book.exchanges.forEach(state.apply);
    final before = state.snapshot(defaultUserName);
    final copy = ExpectedState.copyOf(state);

    recorder.record(
      commands: [
        itemCommand(
          'older rename',
          kind: 'setFields',
          time: 8000,
          fields: {'name': 'Käse'},
        ),
        {
          ...noteCommand('create anew', kind: 'create'),
          'fields': {'title': 'Note'},
        },
      ],
      results: [
        {'commandId': 'older rename', 'status': 'ignored'},
        {'commandId': 'create anew', 'status': 'ignored'},
      ],
    );
    copy.apply(recorder.book.exchanges.last);

    expect(copy.snapshot(defaultUserName), before);
  });

  test('copyOf_FirstListSeen_KnowsNoSecondOne', () {
    recorder.record(
      scopes: [
        personalBlock(),
        listBlock('first', records: [listRecord('first')]),
      ],
    );
    final state = ExpectedState();
    recorder.book.exchanges.forEach(state.apply);
    recorder.record(
      scopes: [
        listBlock('second', records: [listRecord('second')]),
      ],
    );

    expect(
      () => ExpectedState.copyOf(state).apply(recorder.book.exchanges.last),
      failsWith('unknown scope second'),
    );
  });

  group('several users', () {
    void recordAccount(String user, {String? userName}) => recorder.record(
      userName: userName ?? user,
      scopes: [
        personalBlock(scopeId: 'personal scope of $user'),
        listBlock('list of $user', records: [listRecord('list of $user')]),
      ],
    );

    ExpectedState recordedState() {
      final state = ExpectedState();
      recorder.book.exchanges.forEach(state.apply);
      return state;
    }

    void applyLast(ExpectedState state) =>
        state.apply(recorder.book.exchanges.last);

    Iterable<String> scopesOf(ExpectedState state, String userName) =>
        state.snapshot(userName)['sync_scopes']!.keys;

    setUp(() {
      recordAccount('user 1');
      recordAccount('user 2');
    });

    test('apply_ListCreatedByEachUser_IsSeenOnlyByItsUser', () {
      for (final user in ['user 1', 'user 2']) {
        recorder.record(
          userName: user,
          commands: [
            listCommand(
              'create list of $user',
              kind: 'create',
              listId: 'second list of $user',
              fields: {'name': user},
            ),
          ],
        );
      }
      final state = recordedState();

      for (final user in ['user 1', 'user 2']) {
        expect(scopesOf(state, user), [
          'personal scope of $user',
          'list of $user',
          'second list of $user',
        ]);
        expect(state.snapshot(user)['shopping_lists']!.keys, [
          'list of $user',
          'second list of $user',
        ]);
      }
    });

    test('apply_SecondUnknownListOfAUser_Fails', () {
      final state = recordedState();
      recorder.record(
        userName: 'user 2',
        scopes: [
          listBlock('unknown', records: [listRecord('unknown')]),
        ],
      );

      expect(() => applyLast(state), failsWith('unknown scope unknown'));
    });

    final failsWithAccess = failsWith(
      'device c of user 2 has access to the scope list of user 1 of user 1',
    );

    test('apply_AnswerNamesAScopeOfAnotherUser_Fails', () {
      final state = recordedState();

      recorder.record(
        deviceName: 'device c',
        userName: 'user 2',
        scopes: [listBlock('list of user 1')],
      );
      expect(() => applyLast(state), failsWithAccess);

      recorder.record(
        deviceName: 'device c',
        userName: 'user 2',
        removedScopes: [
          {'scopeId': 'list of user 1', 'removedByOwnAccount': false},
        ],
      );
      expect(() => applyLast(state), failsWithAccess);
    });

    for (final status in ['applied', 'ignored']) {
      test('apply_Command_${status}_InAScopeOfAnotherUser_Fails', () {
        final rename = listCommand(
          'rename',
          kind: 'setFields',
          listId: 'list of user 1',
          time: 0,
          fields: {'name': 'Markt'},
        );
        final state = recordedState();
        recorder.record(
          deviceName: 'device c',
          userName: 'user 2',
          commands: [rename],
          results: [resultOf(rename, status)],
        );

        expect(() => applyLast(state), failsWithAccess);
        expect(
          () => state.applyServerWrite(
            serverWriteOf({...rename, 'id': 'server write'}, status),
            userName: 'user 2',
          ),
          failsWith('the server write of user 2 has access'),
        );
      });
    }

    test('endAccount_NextAccount_GetsItsOwnScopesAndLeavesTheOthers', () {
      final state = recordedState();
      final otherBefore = state.snapshot('user 2');

      state.endAccount('user 1');
      expect(scopesOf(state, 'user 1'), isEmpty);

      recordAccount('next account', userName: 'user 1');
      applyLast(state);

      expect(scopesOf(state, 'user 1'), [
        'personal scope of next account',
        'list of next account',
      ]);
      expect(state.snapshot('user 2'), otherBefore);
    });
  });
}
