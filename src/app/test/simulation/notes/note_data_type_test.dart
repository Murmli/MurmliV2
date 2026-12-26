import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:flutter_test/flutter_test.dart';

import 'note_data_type.dart';
import 'note_row.dart';

const _dataType = NoteDataType();
const _serverFields = {
  'title': 'Note',
  'color': 'red',
  'weight': 2,
  'pinned': true,
};
const NoteRow _serverNote = (
  id: 'note',
  scopeId: 'personal',
  title: 'Note',
  style: (color: 'red', weight: 2),
  pinned: true,
);

void main() {
  group('checkLimits', () {
    for (final (kind, fields) in <(SyncCommandKind, Map<String, Object?>)>[
      (SyncCommandKind.create, {'title': ''}),
      (SyncCommandKind.create, {'title': 'n' * 100}),
      (SyncCommandKind.setFields, {'color': null, 'weight': null}),
      (SyncCommandKind.setFields, {'color': 'blue', 'weight': 99.9}),
      (SyncCommandKind.setFields, {'color': 'green', 'weight': 100}),
    ]) {
      test('${kind.name} with $fields passes', () {
        expect(() => _dataType.checkLimits(kind, fields), returnsNormally);
      });
    }

    for (final (kind, fields, field)
        in <(SyncCommandKind, Map<String, Object?>, String)>[
          (SyncCommandKind.create, {'color': 'red', 'weight': 2}, 'title'),
          (SyncCommandKind.setFields, {'title': 'n' * 101}, 'title'),
          (SyncCommandKind.setFields, {'title': null}, 'title'),
          (SyncCommandKind.setFields, {'weight': 2}, 'color'),
          (SyncCommandKind.setFields, {'color': 'red'}, 'weight'),
          (
            SyncCommandKind.setFields,
            {'color': 'pink', 'weight': null},
            'color',
          ),
          (SyncCommandKind.setFields, {'color': null, 'weight': 0}, 'weight'),
          (
            SyncCommandKind.setFields,
            {'color': null, 'weight': 100.1},
            'weight',
          ),
          (
            SyncCommandKind.setFields,
            {'color': null, 'weight': 2.25},
            'weight',
          ),
        ]) {
      test('${kind.name} with $fields fails at $field', () {
        expect(
          () => _dataType.checkLimits(kind, fields),
          throwsA(
            isA<SyncLimitExceededException>().having(
              (exception) => exception.field,
              'field',
              field,
            ),
          ),
        );
      });
    }
  });

  group('records', () {
    late AppDatabase database;

    setUp(() => database = openDeviceDatabase());
    tearDown(() => database.close());

    Future<void> writeServerRecord(
      Map<String, Object?> fields, {
      String recordId = 'note',
      String scopeId = 'personal',
    }) => _dataType.writeServerRecord(
      database,
      scopeId: scopeId,
      recordId: recordId,
      fields: fields,
    );

    Future<void> create(Map<String, Object?> fields) =>
        _dataType.createRecordIfMissing(
          database,
          scopeId: 'personal',
          recordId: 'note',
          fields: fields,
          time: 1000,
        );

    Future<void> update(
      Map<String, Object?> fields, {
      String scopeId = 'personal',
    }) => _dataType.updateRecordIfPresent(
      database,
      scopeId: scopeId,
      recordId: 'note',
      fields: fields,
      time: 1000,
    );

    Future<Iterable<String>> noteIds() async =>
        (await readNotes(database)).map((note) => note.id);

    test('a server record replaces every value of the local one', () async {
      await create({'title': 'Old', 'color': 'blue', 'weight': 0.5});

      await writeServerRecord(_serverFields);

      expect(await readNotes(database), [_serverNote]);
    });

    for (final (description, fields) in [
      ('without title', {..._serverFields}..remove('title')),
      ('without pinned', {..._serverFields}..remove('pinned')),
      ('with a text as weight', {..._serverFields, 'weight': '2'}),
    ]) {
      test('a server record $description cannot be read', () async {
        await expectLater(
          () => writeServerRecord(fields),
          throwsFormatException,
        );
      });
    }

    test('a created note without style is plain and not pinned', () async {
      await create({'title': 'Note'});

      expect(await readNotes(database), [
        (
          id: 'note',
          scopeId: 'personal',
          title: 'Note',
          style: (color: null, weight: null),
          pinned: false,
        ),
      ]);
    });

    test('a create leaves an existing note as it is', () async {
      await writeServerRecord(_serverFields);

      await create({'title': 'Other'});

      expect(await readNotes(database), [_serverNote]);
    });

    test('an update changes only the fields it names', () async {
      await writeServerRecord(_serverFields);

      await update({'title': 'New'});
      expect((await readNotes(database)).single.style, _serverNote.style);
      await update({'color': null, 'weight': 3});

      expect(await readNotes(database), [
        (
          id: 'note',
          scopeId: 'personal',
          title: 'New',
          style: (color: null, weight: 3.0),
          pinned: true,
        ),
      ]);
    });

    test('an update without known fields or in another scope changes '
        'nothing', () async {
      await writeServerRecord(_serverFields);

      await update({'unknown': 1});
      await update({'title': 'New'}, scopeId: 'other');

      expect(await readNotes(database), [_serverNote]);
    });

    test('a deletion hits only the note in its scope', () async {
      await writeServerRecord(_serverFields);
      await writeServerRecord(_serverFields, recordId: 'second');
      Future<void> delete(String scopeId) =>
          _dataType.deleteRecord(database, scopeId: scopeId, recordId: 'note');

      await delete('other');
      expect(await noteIds(), unorderedEquals(['note', 'second']));

      await delete('personal');
      expect(await noteIds(), ['second']);
    });

    test('emptying a scope spares kept notes and other scopes', () async {
      for (final (recordId, scopeId) in [
        ('gone', 'personal'),
        ('kept', 'personal'),
        ('elsewhere', 'other'),
      ]) {
        await writeServerRecord(
          _serverFields,
          recordId: recordId,
          scopeId: scopeId,
        );
      }

      await _dataType.deleteScopeRecords(
        database,
        'personal',
        keptRecordIds: {'kept'},
      );

      expect(await noteIds(), unorderedEquals(['kept', 'elsewhere']));
    });
  });
}
