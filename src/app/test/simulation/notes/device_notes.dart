import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/identifiers/new_uuid.dart';
import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/core/sync/sync_write_transaction.dart';
import 'package:app/app/features/shopping_list/providers/shopping_write_guard.dart';
import 'package:drift/drift.dart';

import '../device/simulated_device.dart';
import 'note_data_type.dart';
import 'note_row.dart';

const _dataType = NoteDataType();

/// Writes notes through the entry the repositories of the app use. A change
/// returns false if the app refused it because the account may not write.
class DeviceNotes {
  DeviceNotes(this._device);

  final SimulatedDevice _device;

  /// Returns the id of the note, null if the app refused it.
  Future<String?> create(String title, {NoteStyle? style}) async {
    final noteId = newUuid();
    final isWritten = await _write(
      (transaction) => transaction.create(
        dataType: _dataType,
        scopeId: transaction.personalScopeId,
        recordId: noteId,
        fields: {'title': title, ...?style?.toFields()},
      ),
    );
    return isWritten ? noteId : null;
  }

  Future<bool> changeTitle(NoteRow note, String title) =>
      _setFields(note, {'title': title});

  Future<bool> changeStyle(NoteRow note, NoteStyle style) =>
      _setFields(note, style.toFields());

  Future<bool> delete(NoteRow note) => _write(
    (transaction) => transaction.delete(
      dataType: _dataType,
      scopeId: note.scopeId,
      recordId: note.id,
    ),
  );

  Future<bool> _setFields(NoteRow note, Map<String, Object?> fields) => _write(
    (transaction) => transaction.setFields(
      dataType: _dataType,
      scopeId: note.scopeId,
      recordId: note.id,
      fields: fields,
    ),
  );

  Future<bool> _write(
    Future<void> Function(SyncWriteTransaction transaction) action,
  ) => _device.changes.run(
    'writing the note',
    (container) => guardShoppingWrite(
      () => container.read(syncCoreProvider).write(action),
    ),
  );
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
