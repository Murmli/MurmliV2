import 'package:flutter/foundation.dart';

/// Not a dart_mappable class: its mapper would print the secret in the text of
/// this class and of every state that contains it.
@immutable
class ReceivedInvitation {
  const ReceivedInvitation({required this.secret, required this.operationId});

  final String secret;

  /// Lets the server recognize a repeated attempt to join.
  final String operationId;
}
