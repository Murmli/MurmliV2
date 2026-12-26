import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/core/sync/data_types/sync_field_reading.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'note_row.dart';

const notesTable = 'simulation_notes';
const noteColors = ['red', 'green', 'blue'];
const _maxTitleLength = 100;
const _maxWeight = 100;

/// The database of a device with the table of the notes, which the app does not
/// know.
AppDatabase openDeviceDatabase() => AppDatabase(
  NativeDatabase.memory(
    setup: (database) => database.execute(
      'CREATE TABLE $notesTable (id TEXT PRIMARY KEY, scope_id TEXT NOT NULL, '
      'title TEXT NOT NULL, color TEXT, weight REAL, pinned INTEGER NOT NULL)',
    ),
  ),
);

/// The app's side of the artificial type the test server registers as
/// `testNote`. Only the server writes `pinned`.
class NoteDataType implements SyncDataType {
  const NoteDataType();

  @override
  String get name => 'testNote';

  @override
  String? get rootScopeKind => null;

  @override
  void checkLimits(SyncCommandKind kind, Map<String, Object?> fields) {
    void check(String field, {required bool isRequired, required bool valid}) {
      if ((isRequired || fields.containsKey(field)) && !valid) {
        throw SyncLimitExceededException(dataType: name, field: field);
      }
    }

    check(
      'title',
      isRequired: kind == SyncCommandKind.create,
      valid: switch (fields['title']) {
        final String title => title.length <= _maxTitleLength,
        _ => false,
      },
    );
    // The server refuses a command that names only a part of the group.
    final namesStyle =
        fields.containsKey('color') || fields.containsKey('weight');
    check(
      'color',
      isRequired: namesStyle,
      valid:
          fields.containsKey('color') &&
          [null, ...noteColors].contains(fields['color']),
    );
    check(
      'weight',
      isRequired: namesStyle,
      valid:
          fields.containsKey('weight') &&
          switch (fields['weight']) {
            null => true,
            final num weight =>
              weight > 0 &&
                  weight <= _maxWeight &&
                  num.parse(weight.toStringAsFixed(1)) == weight,
            _ => false,
          },
    );
  }

  @override
  Future<void> writeServerRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
  }) => _insert(database, 'INSERT OR REPLACE', (
    id: recordId,
    scopeId: scopeId,
    title: readRequiredField<String>(fields, 'title'),
    style: (
      color: readOptionalField<String>(fields, 'color'),
      weight: readOptionalField<num>(fields, 'weight')?.toDouble(),
    ),
    pinned: readRequiredField<bool>(fields, 'pinned'),
  ));

  @override
  Future<void> createRecordIfMissing(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) => _insert(database, 'INSERT OR IGNORE', (
    id: recordId,
    scopeId: scopeId,
    title: fields['title'] as String? ?? '',
    style: (
      color: fields['color'] as String?,
      weight: (fields['weight'] as num?)?.toDouble(),
    ),
    pinned: false,
  ));

  Future<void> _insert(AppDatabase database, String insert, NoteRow note) =>
      database.customInsert(
        '$insert INTO $notesTable (id, scope_id, title, color, weight, pinned) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        variables: [
          Variable(note.id),
          Variable(note.scopeId),
          Variable(note.title),
          Variable(note.style.color),
          Variable(note.style.weight),
          Variable(note.pinned),
        ],
      );

  @override
  Future<void> updateRecordIfPresent(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
    required Map<String, Object?> fields,
    required int time,
  }) async {
    final changes = {
      if (fields case {'title': final String title}) 'title': title,
      if (fields case {'color': final String? color}) 'color': color,
      if (fields case {'weight': final num? weight})
        'weight': weight?.toDouble(),
    };
    if (changes.isEmpty) {
      return;
    }
    await database.customUpdate(
      'UPDATE $notesTable '
      'SET ${[for (final column in changes.keys) '$column = ?'].join(', ')} '
      'WHERE scope_id = ? AND id = ?',
      variables: [
        for (final value in changes.values) Variable(value),
        Variable(scopeId),
        Variable(recordId),
      ],
    );
  }

  @override
  Future<void> deleteRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
  }) => database.customUpdate(
    'DELETE FROM $notesTable WHERE scope_id = ? AND id = ?',
    variables: [Variable(scopeId), Variable(recordId)],
  );

  @override
  Future<void> deleteScopeRecords(
    AppDatabase database,
    String scopeId, {
    Set<String> keptRecordIds = const {},
  }) => database.customUpdate(
    'DELETE FROM $notesTable WHERE scope_id = ? AND id NOT IN '
    '(SELECT value FROM json_each(?))',
    variables: [
      Variable(scopeId),
      Variable(jsonEncode([...keptRecordIds])),
    ],
  );

  @override
  Future<void> deleteAllRecords(AppDatabase database) =>
      database.customUpdate('DELETE FROM $notesTable');

  @override
  Future<String?> scopeLabel(AppDatabase database, String scopeId) async =>
      null;
}

Future<List<NoteRow>> readNotes(AppDatabase database) async => [
  for (final row
      in await database.customSelect('SELECT * FROM $notesTable').get())
    (
      id: row.read<String>('id'),
      scopeId: row.read<String>('scope_id'),
      title: row.read<String>('title'),
      style: (
        color: row.readNullable<String>('color'),
        weight: row.readNullable<double>('weight'),
      ),
      pinned: row.read<bool>('pinned'),
    ),
];
