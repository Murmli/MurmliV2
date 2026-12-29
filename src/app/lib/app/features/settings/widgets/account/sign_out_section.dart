import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../providers/account_actions_provider.dart';
import 'sign_out.dart';

class SignOutSection extends ConsumerWidget {
  const SignOutSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runningAction = ref.watch(accountActionsProvider);
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.logout_rounded,
          title: context.t.settings.account.signOut,
          trailing: runningAction == AccountAction.signOut
              ? const CompactProgressIndicator(
                  size: CompactProgressIndicatorSize.small,
                )
              : null,
          onTap: runningAction != null
              ? null
              : () => unawaited(signOut(context, ref)),
        ),
      ],
    );
  }
}
