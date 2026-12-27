import 'package:flutter/foundation.dart';

import 'flavor.dart';

final _developmentInvitationLinks = Uri.https('dev.murmli.de');

class AppEndpoints {
  const AppEndpoints._({
    required this.api,
    required this.auth,
    required this.invitationLinks,
  });

  factory AppEndpoints.of(Flavor flavor, TargetPlatform platform) {
    // The Android emulator reaches the host's loopback only via 10.0.2.2.
    final host = platform == TargetPlatform.android ? '10.0.2.2' : 'localhost';
    return switch (flavor) {
      Flavor.local => AppEndpoints._(
        api: Uri(scheme: 'http', host: host, port: 5020),
        auth: Uri(scheme: 'http', host: host, port: 5021),
        invitationLinks: _developmentInvitationLinks,
      ),
      Flavor.development => AppEndpoints._(
        api: Uri.https('api.dev.murmli.de'),
        auth: Uri.https('id.dev.murmli.de'),
        invitationLinks: _developmentInvitationLinks,
      ),
      Flavor.production => throw UnimplementedError(
        'The production flavor has no endpoints until the release.',
      ),
    };
  }

  final Uri api;
  final Uri auth;

  /// The website whose address the server puts into the links of invitations.
  final Uri invitationLinks;
}
