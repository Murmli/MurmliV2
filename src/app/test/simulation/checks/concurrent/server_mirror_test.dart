import 'package:flutter_test/flutter_test.dart';

import '../recorded_exchanges.dart';
import 'server_mirror.dart';

Json _item(String id, {String name = 'Milch', String? changedBy}) => {
  'dataType': 'shoppingListItem',
  'id': id,
  'fields': {
    'name': name,
    'quantity': 2,
    'unit': 'liter',
    'category': 'dairy',
    'checked': true,
    'aiPending': true,
    'language': 'de',
    'createdAt': 1000,
    'changedAt': 2000,
    'changedBy': changedBy,
  },
};

void main() {
  late ExchangeRecorder recorder;
  late ServerMirror mirror;

  setUp(() {
    recorder = ExchangeRecorder();
    mirror = ServerMirror();
  });

  void receive({
    List<Json> scopes = const [],
    List<Json> removedScopes = const [],
    bool coversAllScopes = false,
  }) {
    recorder.record(
      scopes: scopes,
      removedScopes: removedScopes,
      coversAllScopes: coversAllScopes,
    );
    mirror.apply(recorder.book.exchanges.last.response!);
  }

  Iterable<String> keysIn(String table) => mirror.snapshot[table]!.keys;

  Object? nameOf(String itemId) =>
      mirror.snapshot['shopping_list_items']![itemId]!['name'];

  /// Two lists, the first with two items, and the personal scope.
  void receiveFirstState() => receive(
    scopes: [
      personalBlock(
        records: [
          profileRecord(),
          statusRecord(),
          {
            'dataType': 'accountSettings',
            'id': personalScopeId,
            'fields': {'language': 'german', 'sendErrorReports': null},
          },
          {
            'dataType': 'testNote',
            'id': 'note',
            'fields': {
              'title': 'Note',
              'color': null,
              'weight': 2,
              'pinned': true,
            },
          },
        ],
        fullState: true,
      ),
      listBlock(
        'list',
        records: [
          listRecord('list', name: 'Einkauf'),
          _item('milk', changedBy: 'member of list'),
          _item('bread', name: 'Brot'),
        ],
        fullState: true,
      ),
      listBlock('other', records: [listRecord('other')], fullState: true),
    ],
    coversAllScopes: true,
  );

  test('apply_FullState_ShowsScopesRecordsAndMembers', () {
    receiveFirstState();

    expect(keysIn('sync_scopes'), [personalScopeId, 'list', 'other']);
    expect(mirror.snapshot['shopping_lists'], {
      'list': {'id': 'list', 'name': 'Einkauf'},
      'other': {'id': 'other', 'name': ''},
    });
    expect(mirror.snapshot['shopping_list_items']!['milk'], {
      'id': 'milk',
      'scopeId': 'list',
      'name': 'Milch',
      'quantity': 2.0,
      'unit': 'liter',
      'category': 'dairy',
      'checked': true,
      'aiPending': true,
      'language': 'de',
      'createdAt': 1000,
      'changedAt': 2000,
      'changedBy': 'member of list',
    });
    expect(mirror.snapshot['account_profiles'], {
      personalScopeId: {
        'scopeId': personalScopeId,
        'displayName': 'Murmli',
        'displayNameConfirmed': false,
      },
    });
    expect(mirror.snapshot['account_statuses'], {personalScopeId: statusRow()});
    expect(mirror.snapshot['account_settings'], {
      personalScopeId: {
        'scopeId': personalScopeId,
        'language': 'german',
        'sendErrorReports': null,
      },
    });
    expect(mirror.snapshot['simulation_notes'], {
      'note': {
        'id': 'note',
        'scopeId': personalScopeId,
        'title': 'Note',
        'color': null,
        'weight': 2.0,
        'pinned': true,
      },
    });
    expect(keysIn('sync_members'), [
      'list/member of list',
      'other/member of other',
    ]);
  });

  test('apply_Changes_ReplacesOnlyNamedRecordsAndTheMembers', () {
    receiveFirstState();

    receive(
      scopes: [
        listBlock(
          'list',
          records: [_item('milk', name: 'Sojamilch')],
          deletedRecords: [
            {'dataType': 'shoppingListItem', 'id': 'bread'},
          ],
          memberName: 'Anna',
        ),
      ],
    );

    expect(keysIn('shopping_list_items'), ['milk']);
    expect(nameOf('milk'), 'Sojamilch');
    expect(keysIn('shopping_lists'), ['list', 'other']);
    expect(
      mirror.snapshot['sync_members']!['list/member of list']!['name'],
      'Anna',
    );
  });

  test('apply_FullStateOfOneScope_DropsItsMissingRecordsOnly', () {
    receiveFirstState();

    receive(
      scopes: [
        listBlock(
          'list',
          records: [
            listRecord('list'),
            _item('bread', name: 'Brot'),
          ],
          fullState: true,
        ),
      ],
    );

    expect(keysIn('shopping_list_items'), ['bread']);
    expect(keysIn('sync_scopes'), containsAll([personalScopeId, 'other']));
  });

  test('apply_RemovedScope_RemovesEverythingInIt', () {
    receiveFirstState();

    receive(
      removedScopes: [
        {'scopeId': 'list', 'removedByOwnAccount': true},
      ],
    );

    expect(keysIn('sync_scopes'), [personalScopeId, 'other']);
    expect(keysIn('shopping_lists'), ['other']);
    expect(keysIn('shopping_list_items'), isEmpty);
    expect(keysIn('sync_members'), ['other/member of other']);
    expect(keysIn('account_settings'), [personalScopeId]);
  });

  test('apply_CoversAllScopes_RemovesScopesItDoesNotName', () {
    receiveFirstState();

    receive(
      scopes: [
        personalBlock(fullState: true),
        listBlock('other', records: [listRecord('other')], fullState: true),
      ],
      coversAllScopes: true,
    );

    expect(keysIn('sync_scopes'), unorderedEquals([personalScopeId, 'other']));
    expect(keysIn('shopping_lists'), ['other']);
    expect(keysIn('account_settings'), isEmpty);
    expect(keysIn('simulation_notes'), isEmpty);
  });

  test('clear_AfterAnswers_LeavesNoRow', () {
    receiveFirstState();

    mirror.clear();

    expect(mirror.snapshot.values, everyElement(isEmpty));
  });
}
