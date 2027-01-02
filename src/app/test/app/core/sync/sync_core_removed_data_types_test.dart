import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/core/sync/data_types/sync_data_types_provider.dart';
import 'package:app/app/core/sync/sync_notice.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/preferences.dart';
import '../../../helpers/provider_container.dart';
import 'sync_test_setup.dart';
import 'test_data_types.dart';

const _listScopeId = 'list-scope';

Map<String, Object?> _record(
  String dataType,
  String recordId,
  Map<String, Object?> fields,
) => {'dataType': dataType, 'id': recordId, 'fields': fields};

Map<String, Object?> _listScopeBlock() => scopeBlock(
  _listScopeId,
  kind: 'retiredBoard',
  fullState: true,
  records: [
    _record('retiredBoard', _listScopeId, {'name': 'Groceries'}),
    _record('retiredCard', 'item-1', {
      'name': 'Milk',
      'category': 'dairy',
      'checked': false,
      'language': 'de',
    }),
  ],
  members: [serverMember('own-member', name: 'Me', isOwn: true)],
);

void main() {
  test('syncDataTypes registers the account profile, the account status, the '
      'account settings and the three shopping list data types', () async {
    final container = createContainer(await createPreferences({}));

    final names = [
      for (final dataType in container.read(syncDataTypesProvider))
        dataType.name,
    ];

    expect(names, [
      'accountProfile',
      'accountStatus',
      'accountSettings',
      'shoppingList',
      'shoppingListItem',
      'shoppingCategoryOrder',
    ]);
  });

  group('SyncCore without an unregistered root data type', () {
    late SyncTestHarness harness;

    setUp(() async {
      harness = await SyncTestHarness.start(
        dataTypes: const [...testDataTypes, AccountSettingsDataType()],
      );
    });

    test(
      'runRound skips records of unregistered data types without a report '
      'and applies the account settings and notes of the same response',
      () async {
        harness.answerFirstRound(
          records: [
            serverRecord(testNote, 'note-1', 'one'),
            _record('accountSettings', personalScopeId, {'language': 'german'}),
            _record('retiredOrder', personalScopeId, {
              'categories': ['frozen'],
            }),
          ],
          scopes: [_listScopeBlock()],
        );

        final outcome = await harness.core.runRound();

        expect(outcome, roundOutcome);
        expect(await testNote.readRecords(harness.database), {'note-1': 'one'});
        expect(await testBoard.readRecords(harness.database), isEmpty);
        expect(await testCard.readRecords(harness.database), isEmpty);
        final settings = await harness.database
            .select(harness.database.accountSettings)
            .getSingle();
        expect(settings.language, 'german');
        expect((await harness.readState()).token, firstToken);
        expect(
          await harness.readScopeIds(),
          unorderedEquals([personalScopeId, _listScopeId]),
        );
        expect(await harness.core.watchNotices().first, isEmpty);
        expect(
          harness.crashReporter.calls,
          everyElement(isNot(startsWith('problem '))),
        );
        expect([
          for (final log in harness.container.read(talkerProvider).history)
            log.generateTextMessage(),
        ], everyElement(isNot(anyOf(contains('Groceries'), contains('Milk')))));
      },
    );

    test('runRound removes a foreign scope of an unregistered data type with a '
        'removedScope notice without label and no report', () async {
      await harness.completeFirstRound(scopes: [_listScopeBlock()]);
      harness.server.answer(
        (_) => harness.response(
          token: 'second-token',
          removedScopes: [
            {'scopeId': _listScopeId, 'removedByOwnAccount': false},
          ],
        ),
      );

      await harness.core.runRound();

      expect(await harness.readScopeIds(), [personalScopeId]);
      expect(
        [
          for (final notice in await harness.core.watchNotices().first)
            (notice.kind, notice.scopeId, notice.label),
        ],
        [(SyncNoticeKind.removedScope, _listScopeId, null)],
      );
      expect(
        harness.crashReporter.calls,
        everyElement(isNot(startsWith('problem '))),
      );
    });

    test('runRound sends a queued command of an unregistered data type and '
        'drops it with a rejectedCommand notice while the queued note is '
        'applied', () async {
      await harness.completeFirstRound();
      await harness.database
          .into(harness.database.syncCommands)
          .insert(
            SyncCommandsCompanion.insert(
              id: 'list-command',
              kind: 'setFields',
              scopeId: _listScopeId,
              dataType: 'retiredCard',
              recordId: 'item-1',
              fields: const Value('{"checked":true}'),
              time: harness.now.millisecondsSinceEpoch,
            ),
          );
      await harness.create(testNote, 'note-2', 'two');
      harness.server.answer(
        (requestBody) => harness.response(
          token: 'second-token',
          results: [
            for (final commandId in sentCommandIds(requestBody))
              commandId == 'list-command'
                  ? commandResult(commandId, 'rejected', reason: 'invalid')
                  : commandResult(commandId, 'applied'),
          ],
        ),
      );

      await harness.core.runRound();

      expect(
        sentCommandIds(harness.server.requestBodies.last),
        contains('list-command'),
      );
      expect(await harness.readCommands(), isEmpty);
      expect(
        [
          for (final notice in await harness.core.watchNotices().first)
            (notice.kind, notice.dataType, notice.recordId, notice.reason),
        ],
        [(SyncNoticeKind.rejectedCommand, 'retiredCard', 'item-1', 'invalid')],
      );
      expect(await testNote.readRecords(harness.database), {'note-2': 'two'});
      expect(
        harness.crashReporter.calls,
        everyElement(isNot(startsWith('problem '))),
      );
    });
  });
}
