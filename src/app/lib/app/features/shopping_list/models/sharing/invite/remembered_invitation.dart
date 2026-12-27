import 'package:flutter/foundation.dart';

/// Not a dart_mappable class: its mapper would print the link, which holds the
/// secret, in the text of this class and of every state that contains it.
@immutable
class RememberedInvitation {
  const RememberedInvitation({
    required this.invitationId,
    required this.link,
    this.fullValidity,
  });

  final String invitationId;
  final String link;

  /// What remained when the server first listed the invitation, `null` until
  /// then.
  final Duration? fullValidity;
}
