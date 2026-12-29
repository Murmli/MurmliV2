import '../../database/app_database.dart';
import 'sync_data_type.dart';

/// The only record of a scope has the id of the scope.
mixin SingleRecordDataType implements SyncDataType {
  void requireScopeRecordId({
    required String scopeId,
    required String recordId,
  }) {
    if (recordId != scopeId) {
      throw const FormatException('the id differs from the scope');
    }
  }

  @override
  Future<void> deleteRecord(
    AppDatabase database, {
    required String scopeId,
    required String recordId,
  }) async {
    if (recordId == scopeId) {
      await deleteScopeRecords(database, scopeId);
    }
  }
}
