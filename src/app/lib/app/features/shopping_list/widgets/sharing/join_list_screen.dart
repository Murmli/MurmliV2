import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/router/app_router_provider.dart';
import '../../models/sharing/join_list_state.dart';
import '../../providers/sharing/join_list_provider.dart';
import '../../views/sharing/join_list_view.dart';

class JoinListScreen extends ConsumerWidget {
  const JoinListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final joinList = ref.watch(joinListProvider.notifier);
    ref.listen(joinListProvider, (_, state) {
      if (state is JoinListOpened) {
        final router = ref.read(appRouterProvider)
          // A link may have opened this page above sheets of another list.
          ..popUntilRouteWithName(HomeRoute.name);
        unawaited(
          router.navigate(const HomeRoute(children: [ShoppingListRoute()])),
        );
      }
    });
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          joinList.close();
        }
      },
      child: JoinListView(
        state: ref.watch(joinListProvider),
        onJoin: joinList.join,
        onRetry: joinList.retry,
        onClose: () => unawaited(context.router.maybePop()),
      ),
    );
  }
}
