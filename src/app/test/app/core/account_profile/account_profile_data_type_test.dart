import 'package:app/app/core/account_profile/account_profile_data_type.dart';
import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const dataType = AccountProfileDataType();
  const scopeId = 'personal';
  const anna = {'displayName': 'Anna', 'displayNameConfirmed': false};
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<List<(String, String, bool)>> readProfiles() async => [
    for (final profile in await database.select(database.accountProfiles).get())
      (profile.scopeId, profile.displayName, profile.displayNameConfirmed),
  ];

  Future<void> writeServerProfile(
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
        'profile', () {
      expect(
        () => dataType.checkLimits(kind, anna),
        throwsA(isA<SyncLimitExceededException>()),
      );
    });
  }

  for (final (description, recordId, fields) in [
    ('an id that differs from its scope', 'other', anna),
    ('no name', scopeId, {'displayNameConfirmed': true}),
    (
      'a name that is no text',
      scopeId,
      {'displayName': 1, 'displayNameConfirmed': true},
    ),
    ('no confirmation', scopeId, {'displayName': 'Anna'}),
    (
      'a confirmation that is no boolean',
      scopeId,
      {'displayName': 'Anna', 'displayNameConfirmed': 1},
    ),
  ]) {
    test('writeServerRecord with $description throws a FormatException and '
        'keeps the stored profile', () async {
      await writeServerProfile(anna);

      await expectLater(
        writeServerProfile(fields, recordId: recordId),
        throwsFormatException,
      );

      expect(await readProfiles(), [(scopeId, 'Anna', false)]);
    });
  }

  test('deleteScopeRecords keeps a profile the full state contains and '
      'deletes it otherwise', () async {
    await writeServerProfile(anna);

    await dataType.deleteScopeRecords(
      database,
      scopeId,
      keptRecordIds: {scopeId},
    );
    expect(await readProfiles(), hasLength(1));

    await dataType.deleteScopeRecords(database, 'other');
    expect(await readProfiles(), hasLength(1));

    await dataType.deleteScopeRecords(database, scopeId);
    expect(await readProfiles(), isEmpty);
  });
}
