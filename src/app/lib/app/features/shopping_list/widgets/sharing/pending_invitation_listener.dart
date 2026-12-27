import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/router/app_router_provider.dart';
import '../../providers/sharing/pending_invitation_provider.dart';

/// Opens the join page for a pending invitation, also for one that waited for
/// the sign-in and the name step, because the guards drop the page asked for.
class PendingInvitationListener extends HookConsumerWidget {
  const PendingInvitationListener({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOpeningScheduled = useRef(false);

    void openJoinPage() {
      if (isOpeningScheduled.value) {
        return;
      }
      isOpeningScheduled.value = true;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          isOpeningScheduled.value = false;
          if (!context.mounted || ref.read(pendingInvitationProvider) == null) {
            return;
          }
          final router = ref.read(appRouterProvider);
          if (router.stack.every((page) => page.name != JoinListRoute.name)) {
            unawaited(router.push(const JoinListRoute()));
          }
        })
        // An invitation may arrive while nothing else asks for a frame.
        ..ensureVisualUpdate();
    }

    useEffect(() {
      openJoinPage();
      return null;
    }, const []);
    ref.listen(pendingInvitationProvider, (_, invitation) {
      if (invitation != null) {
        openJoinPage();
      }
    });
    return child;
  }
}
