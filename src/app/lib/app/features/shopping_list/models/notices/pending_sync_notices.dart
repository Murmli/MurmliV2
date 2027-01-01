import 'package:dart_mappable/dart_mappable.dart';

part 'pending_sync_notices.mapper.dart';

@MappableClass()
class PendingSyncNotices with PendingSyncNoticesMappable {
  const PendingSyncNotices({
    this.removedListNoticeIds = const [],
    this.removedListNames = const [],
    this.unappliedChangeNoticeIds = const [],
    this.isClockAhead = false,
    this.isRejectedForAccount = false,
  });

  final List<int> removedListNoticeIds;

  /// Empty for an unnamed list, the view substitutes the localized default.
  final List<String> removedListNames;

  final List<int> unappliedChangeNoticeIds;

  /// Whether at least one change was not applied because the clock of the
  /// device is ahead.
  final bool isClockAhead;

  /// Whether the server rejected at least one change because the account may
  /// not write.
  final bool isRejectedForAccount;
}
