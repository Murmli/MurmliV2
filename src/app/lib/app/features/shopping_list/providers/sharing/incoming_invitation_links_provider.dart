import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/links/incoming_links_provider.dart';
import '../../../../core/logging/talker_provider.dart';
import 'pending_invitation_provider.dart';

part 'incoming_invitation_links_provider.g.dart';

/// Receives the invitation links that open the app. Must not start before the
/// session is restored, because the platform delivers the start link at once.
@Riverpod(keepAlive: true)
void incomingInvitationLinks(Ref ref) {
  final subscription = ref
      .watch(incomingLinksProvider)()
      .listen(
        (link) => ref.read(pendingInvitationProvider.notifier).receive(link),
        // The text of the error could contain a link.
        onError: (Object _) => ref
            .read(talkerProvider)
            .warning('Receiving a link that opened the app failed'),
      );
  ref.onDispose(() => unawaited(subscription.cancel()));
}
