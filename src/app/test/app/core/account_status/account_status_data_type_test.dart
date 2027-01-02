import 'package:app/app/core/account_status/account_status_data_type.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const dataType = AccountStatusDataType();
  const scopeId = 'personal';
  const fields = {
    'mayWrite': true,
    'mayShare': false,
    'mayTakeOverOwnership': true,
    'refundLocked': false,
    'reason': 'credits',
  };
  const storedRow = AccountStatusRow(
    scopeId: scopeId,
    mayWrite: true,
    mayShare: false,
    mayTakeOverOwnership: true,
    refundLocked: false,
    reason: 'credits',
  );
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<List<AccountStatusRow>> readStatuses() =>
      database.select(database.accountStatuses).get();

  Future<void> writeServerStatus(
    Map<String, Object?> fields, {
    String recordId = scopeId,
  }) => dataType.writeServerRecord(
    database,
    scopeId: scopeId,
    recordId: recordId,
    fields: fields,
  );

  for (final kind in SyncCommandKind.values) {
    test('checkLimits of a ${kind.name} throws, as only the server writes the '
        'status', () {
      expect(
        () => dataType.checkLimits(kind, fields),
        throwsA(isA<SyncLimitExceededException>()),
      );
    });
  }

  for (final (description, recordId, unreadableFields) in [
    ('an id that differs from its scope', 'other', fields),
    for (final field in fields.keys) ...[
      ('no $field', scopeId, {...fields}..remove(field)),
      ('a $field of the wrong type', scopeId, {...fields, field: 1}),
    ],
  ]) {
    test('writeServerRecord with $description throws a FormatException and '
        'keeps the stored status', () async {
      await writeServerStatus(fields);

      await expectLater(
        writeServerStatus(unreadableFields, recordId: recordId),
        throwsFormatException,
      );

      expect(await readStatuses(), [storedRow]);
    });
  }

  test('deleteScopeRecords keeps a status the full state contains and '
      'deletes it otherwise', () async {
    await writeServerStatus(fields);

    await dataType.deleteScopeRecords(
      database,
      scopeId,
      keptRecordIds: {scopeId},
    );
    expect(await readStatuses(), hasLength(1));

    await dataType.deleteScopeRecords(database, 'other');
    expect(await readStatuses(), hasLength(1));

    await dataType.deleteScopeRecords(database, scopeId);
    expect(await readStatuses(), isEmpty);
  });
}
