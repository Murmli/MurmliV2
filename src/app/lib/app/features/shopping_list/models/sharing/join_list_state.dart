import 'package:dart_mappable/dart_mappable.dart';

part 'join_list_state.mapper.dart';

@MappableEnum()
enum JoinListFailureReason {
  expired(isRetryable: false),
  invalid(isRetryable: false),
  unsupported(isRetryable: false),
  listFull,
  tooManySharedLists,
  rateLimited,
  unanswered,
  failed;

  const JoinListFailureReason({this.isRetryable = true});

  final bool isRetryable;
}

@MappableClass()
sealed class JoinListState with JoinListStateMappable {
  const JoinListState();
}

@MappableClass()
final class JoinListLoading extends JoinListState with JoinListLoadingMappable {
  const JoinListLoading();
}

@MappableClass()
final class JoinListPreview extends JoinListState with JoinListPreviewMappable {
  const JoinListPreview({
    required this.listName,
    required this.ownerName,
    this.isJoining = false,
  });

  /// Empty for a list without a name.
  final String listName;
  final String ownerName;
  final bool isJoining;
}

@MappableClass()
final class JoinListJoined extends JoinListState with JoinListJoinedMappable {
  const JoinListJoined({required this.listId, this.isListDelayed = false});

  final String listId;

  /// The sync round after joining ended without the list.
  final bool isListDelayed;
}

@MappableClass()
final class JoinListOpened extends JoinListState with JoinListOpenedMappable {
  const JoinListOpened();
}

@MappableClass()
final class JoinListFailed extends JoinListState with JoinListFailedMappable {
  const JoinListFailed(this.reason, {this.retryAfter});

  final JoinListFailureReason reason;
  final Duration? retryAfter;
}
