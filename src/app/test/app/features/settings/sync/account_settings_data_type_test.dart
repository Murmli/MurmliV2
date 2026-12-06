import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const dataType = AccountSettingsDataType();
  const scopeId = 'personal';
  late AppDatabase database;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
  });

  Future<List<(String, String?, bool?)>> readSettings() async => [
    for (final settings
        in await database.select(database.accountSettings).get())
      (settings.scopeId, settings.language, settings.sendErrorReports),
  ];

  Future<void> writeServerSettings(Map<String, Object?> fields) =>
      dataType.writeServerRecord(
        database,
        scopeId: scopeId,
        recordId: scopeId,
        fields: fields,
      );

  Future<void> createSettings(
    Map<String, Object?> fields, {
    String recordId = scopeId,
  }) => dataType.createRecordIfMissing(
    database,
    scopeId: scopeId,
    recordId: recordId,
    fields: fields,
    time: 1000,
  );

  Future<void> updateSettings(Map<String, Object?> fields) =>
      dataType.updateRecordIfPresent(
        database,
        scopeId: scopeId,
        recordId: scopeId,
        fields: fields,
        time: 1000,
      );

  group('checkLimits', () {
    test('a create with one setting and a setFields with both pass', () {
      dataType
        ..checkLimits(SyncCommandKind.create, {'sendErrorReports': false})
        ..checkLimits(SyncCommandKind.setFields, {
          'language': 'german',
          'sendErrorReports': true,
        });
    });

    for (final (description, fields) in [
      ('a language that is no text', {'language': 1}),
      ('a null language', {'language': null}),
      ('error reports that are no boolean', {'sendErrorReports': 'false'}),
      ('null error reports', {'sendErrorReports': null}),
    ]) {
      test('a setFields with $description throws', () {
        expect(
          () => dataType.checkLimits(SyncCommandKind.setFields, fields),
          throwsA(isA<SyncLimitExceededException>()),
        );
      });
    }
  });

  group('writeServerRecord', () {
    test(
      'replaces the stored settings and keeps an unknown language',
      () async {
        await writeServerSettings({
          'language': 'german',
          'sendErrorReports': true,
        });

        await writeServerSettings({
          'language': 'french',
          'sendErrorReports': false,
          'theme': 'dark',
        });

        expect(await readSettings(), [(scopeId, 'french', false)]);
      },
    );

    test('with null and missing settings stores them as not set', () async {
      await writeServerSettings({
        'language': 'german',
        'sendErrorReports': true,
      });

      await writeServerSettings({'language': null});

      expect(await readSettings(), [(scopeId, null, null)]);
    });

    for (final (description, recordId, fields) in [
      ('an id that differs from its scope', 'other', {'language': 'german'}),
      ('a language that is no text', scopeId, {'language': 1}),
      ('error reports that are no boolean', scopeId, {'sendErrorReports': 0}),
    ]) {
      test('a record with $description throws a FormatException', () {
        expect(
          dataType.writeServerRecord(
            database,
            scopeId: scopeId,
            recordId: recordId,
            fields: fields,
          ),
          throwsFormatException,
        );
      });
    }
  });

  group('createRecordIfMissing', () {
    test('without settings stores the sent setting and leaves the other '
        'unset', () async {
      await createSettings({'sendErrorReports': false});

      expect(await readSettings(), [(scopeId, null, false)]);
    });

    test('on existing settings changes only the sent setting', () async {
      await writeServerSettings({
        'language': 'english',
        'sendErrorReports': true,
      });

      await createSettings({'sendErrorReports': false});

      expect(await readSettings(), [(scopeId, 'english', false)]);
    });

    test('with an id that differs from the scope creates nothing', () async {
      await createSettings({'language': 'german'}, recordId: 'other');

      expect(await readSettings(), isEmpty);
    });
  });

  group('updateRecordIfPresent', () {
    test('changes only the sent setting', () async {
      await writeServerSettings({
        'language': 'english',
        'sendErrorReports': true,
      });

      await updateSettings({'language': 'german'});

      expect(await readSettings(), [(scopeId, 'german', true)]);
    });

    test('without settings creates nothing', () async {
      await updateSettings({'language': 'german'});

      expect(await readSettings(), isEmpty);
    });
  });
}
