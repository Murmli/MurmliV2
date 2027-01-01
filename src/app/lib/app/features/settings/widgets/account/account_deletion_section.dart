import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../core/purchases/subscription/read_subscription_continuation.dart';
import '../../../../core/purchases/subscription/subscription_continuation.dart';
import '../../../../core/purchases/subscription/subscription_store.dart';
import '../../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../../ui_kit/components/dialogs/slide_to_confirm_dialog.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../providers/account_actions_provider.dart';
import 'subscription_deletion_notice.dart';

class AccountDeletionSection extends HookConsumerWidget {
  const AccountDeletionSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runningAction = ref.watch(accountActionsProvider);
    final isReadingSubscription = useState(false);
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.delete_rounded,
          title: context.t.settings.account.deleteAccount,
          isDestructive: true,
          trailing:
              isReadingSubscription.value ||
                  runningAction == AccountAction.deletion
              ? const CompactProgressIndicator(
                  size: CompactProgressIndicatorSize.small,
                )
              : null,
          onTap: isReadingSubscription.value || runningAction != null
              ? null
              : () => unawaited(
                  _deleteAccount(context, ref, isReadingSubscription),
                ),
        ),
      ],
    );
  }

  Future<void> _deleteAccount(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<bool> isReadingSubscription,
  ) async {
    final account = ref.read(signedInAccountProvider);
    bool isSameAccount() =>
        identical(ref.read(signedInAccountProvider), account);

    SubscriptionContinuation? continuation;
    isReadingSubscription.value = true;
    try {
      continuation = await readSubscriptionContinuation(
        ProviderScope.containerOf(context, listen: false),
      );
    } finally {
      if (context.mounted) {
        isReadingSubscription.value = false;
      }
    }
    if (!context.mounted || !isSameAccount()) {
      return;
    }
    if (continuation is RenewingContinuation ||
        continuation is UnknownContinuation) {
      continuation = await showSubscriptionDeletionNotice(
        context,
        continuation,
      );
    }
    if (continuation == null || !context.mounted || !isSameAccount()) {
      return;
    }
    final translations = context.t.settings.account.deleteDialog;
    final isConfirmed = await showSlideToConfirmDialog(
      context,
      icon: Symbols.delete_rounded,
      title: translations.title,
      message: [
        translations.message,
        ?_subscriptionMessageOf(context, continuation),
      ].join('\n\n'),
      cancelLabel: translations.cancel,
      slideLabel: translations.slideToDelete,
    );
    if (isConfirmed && context.mounted && isSameAccount()) {
      await ref.read(accountActionsProvider.notifier).delete();
    }
  }
}

String? _subscriptionMessageOf(
  BuildContext context,
  SubscriptionContinuation continuation,
) {
  final messages = context.t.settings.account.deleteDialog.subscriptionMessages;
  return switch (continuation) {
    NoContinuation() => null,
    RenewingContinuation(:final stores) when stores.length > 1 => messages.both,
    RenewingContinuation(:final stores) =>
      stores.contains(SubscriptionStore.appStore)
          ? messages.appStore
          : messages.googlePlay,
    EndingContinuation() => messages.cancelled,
    UnknownContinuation() => messages.undetermined,
  };
}
