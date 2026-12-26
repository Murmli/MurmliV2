import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../../device/device_snapshot.dart';
import '../../recording/sync_book.dart';
import '../expected_rows.dart';

/// The state of the server as the answers one device received describe it. It
/// uses no code of the app, whose errors it would share.
class ServerMirror {
  final DeviceSnapshot snapshot = emptySnapshot();

  /// Has to see every answer the device received, in their order.
  void apply(RecordedResponse response) {
    final scopes = snapshot[$SyncScopesTable.$name]!;
    if (response.coversAllScopes) {
      final coveredIds = {for (final block in response.scopes) block.scopeId};
      scopes.keys
          .where((scopeId) => !coveredIds.contains(scopeId))
          .toList()
          .forEach(_removeScope);
    }
    for (final scope in response.removedScopes) {
      _removeScope(scope.scopeId);
    }
    response.scopes.forEach(_applyBlock);
  }

  void clear() {
    for (final rows in snapshot.values) {
      rows.clear();
    }
  }

  void _applyBlock(SyncScopeBlock block) {
    final scopeId = block.scopeId;
    if (block.fullState) {
      _removeScope(scopeId);
    }
    snapshot[$SyncScopesTable.$name]![scopeId] = SyncScope(
      scopeId: scopeId,
      kind: block.kind,
    ).toJson();
    for (final record in block.records) {
      final fields = record.fields! as Map<String, Object?>;
      snapshot[tableOf(record.dataType)]![record.id] = rowOf(
        record.dataType,
        scopeId: scopeId,
        recordId: record.id,
        fields: fields,
        // Only items carry the times.
        createdAt: fields['createdAt'] as int? ?? 0,
        changedAt: fields['changedAt'] as int? ?? 0,
        changedBy: fields['changedBy'] as String?,
      );
    }
    for (final record in block.deletedRecords) {
      snapshot[tableOf(record.dataType)]!.remove(record.id);
    }
    snapshot[$SyncMembersTable.$name]!
      ..removeWhere((_, member) => member['scopeId'] == scopeId)
      ..addAll({
        for (final member in block.members)
          '$scopeId/${member.memberId}': memberRowOf(member, scopeId: scopeId),
      });
  }

  void _removeScope(String scopeId) {
    for (final rows in snapshot.values) {
      rows.removeWhere(
        (key, row) => key == scopeId || row['scopeId'] == scopeId,
      );
    }
  }
}
