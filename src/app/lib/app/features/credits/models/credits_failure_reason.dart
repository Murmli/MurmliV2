import 'package:dart_mappable/dart_mappable.dart';

part 'credits_failure_reason.mapper.dart';

@MappableEnum()
enum CreditsFailureReason {
  /// No answer arrived, usually for lack of a network.
  unanswered,

  /// The server refused, failed or sent something unreadable.
  failed,
}
