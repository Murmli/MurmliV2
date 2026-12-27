import 'package:dart_mappable/dart_mappable.dart';

part 'invite_failure.mapper.dart';

@MappableEnum()
enum InviteStep { sync, create, load, revoke, share }

@MappableEnum()
enum InviteFailureReason {
  notOwner(isRetryable: false),
  mayNotShare(isRetryable: false),
  limitReached,
  rateLimited,
  unanswered,
  failed;

  const InviteFailureReason({this.isRetryable = true});

  final bool isRetryable;
}

@MappableClass()
class InviteFailure with InviteFailureMappable {
  const InviteFailure(this.step, this.reason, {this.retryAfter});

  final InviteStep step;
  final InviteFailureReason reason;
  final Duration? retryAfter;
}
