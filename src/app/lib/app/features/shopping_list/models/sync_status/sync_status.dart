import 'package:dart_mappable/dart_mappable.dart';

part 'sync_status.mapper.dart';

/// Covers the whole app, not one list.
@MappableEnum()
enum SyncStatus { synced, syncing, waiting, offline, failing }
