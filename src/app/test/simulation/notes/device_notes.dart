import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_write_transaction.dart';
import 'package:drift/drift.dart';

import '../device/simulated_device.dart';
import 'note_data_type.dart';
import 'note_row.dart';

const _dataType = NoteDataType();

/// Writes notes through the entry the repositories of the app use.
class DeviceNotes {
  DeviceNotes(this._device);

  final SimulatedDevice _device;

  Future<String> create(String title, {NoteStyle? style}) async {
    final noteId = newUuid();
    await _write(
      (transaction) => transaction.create(
        dataType: _dataType,
        scopeId: transaction.personalScopeId,
        recordId: noteId,
        fields: {'title': title, ...?style?.toFields()},
      ),
    );
    return noteId;
  }

  Future<void> changeTitle(NoteRow note, String title) =>
      _setFields(note, {'title': title});

  Future<void> changeStyle(NoteRow note, NoteStyle style) =>
      _setFields(note, style.toFields());

  Future<void> delete(NoteRow note) => _write(
    (transaction) => transaction.delete(
      dataType: _dataType,
      scopeId: note.scopeId,
      recordId: note.id,
    ),
  );

  Future<void> _setFields(NoteRow note, Map<String, Object?> fields) => _write(
    (transaction) => transaction.setFields(
      dataType: _dataType,
      scopeId: note.scopeId,
      recordId: note.id,
      fields: fields,
    ),
  );

  Future<void> _write(
    Future<void> Function(SyncWriteTransaction transaction) action,
  ) async {
    await _device.perform(
      (container) => container.read(syncCoreProvider).write(action),
    );
    await _device.settle();
  }
}

/// Also names a deleted note whose deletion still waits, because the server
/// has it until then and may reject the deletion.
Future<Set<String>> readPossibleNoteIds(AppDatabase database) async {
  final rows = await database
      .customSelect(
        'SELECT id FROM $notesTable UNION '
        'SELECT record_id AS id FROM sync_commands WHERE data_type = ?',
        variables: [Variable(_dataType.name)],
      )
      .get();
  return {for (final row in rows) row.read<String>('id')};
}
