import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/purchases/subscription/read_subscription_continuation.dart';
import '../../../../core/purchases/subscription/subscription_continuation.dart';
import '../../../../core/purchases/subscription/subscription_store.dart';
import '../../../../ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import '../../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/subscription_deletion_notice_kind.dart';
import '../../providers/external_url_launcher_provider.dart';
import '../../views/subscription_deletion_notice_view.dart';
import '../launches_without_error.dart';

bool get _isAppStoreDevice => defaultTargetPlatform == TargetPlatform.iOS;

/// Completes with what a fresh read says once the person continues to the
/// deletion, and with `null` when the notice was closed before.
Future<SubscriptionContinuation?> showSubscriptionDeletionNotice(
  BuildContext context,
  SubscriptionContinuation continuation,
) async {
  final kind = _noticeKindOf(continuation);
  SubscriptionContinuation? latest;
  var isClosing = false;
  await showAsyncConfirmationDialog(
    context,
    onClosing: () => isClosing = true,
    builder: (_, close) => _SubscriptionDeletionNotice(
      kind: kind,
      onChecked: (continuation) {
        if (!isClosing) {
          latest = continuation;
          close();
        }
      },
      onCancel: close,
    ),
  );
  return latest;
}

SubscriptionDeletionNoticeKind _noticeKindOf(
  SubscriptionContinuation continuation,
) {
  final stores = continuation is RenewingContinuation
      ? continuation.stores
      : const <SubscriptionStore>{};
  return switch ((
    stores.contains(SubscriptionStore.appStore),
    stores.contains(SubscriptionStore.googlePlay),
  )) {
    (true, true) =>
      _isAppStoreDevice
          ? SubscriptionDeletionNoticeKind.bothWithAppStoreOnThisDevice
          : SubscriptionDeletionNoticeKind.bothWithGooglePlayOnThisDevice,
    (true, false) =>
      _isAppStoreDevice
          ? SubscriptionDeletionNoticeKind.appStoreOnThisDevice
          : SubscriptionDeletionNoticeKind.appStoreElsewhere,
    (false, true) =>
      _isAppStoreDevice
          ? SubscriptionDeletionNoticeKind.googlePlayElsewhere
          : SubscriptionDeletionNoticeKind.googlePlayOnThisDevice,
    (false, false) => SubscriptionDeletionNoticeKind.undetermined,
  };
}

class _SubscriptionDeletionNotice extends HookConsumerWidget {
  const _SubscriptionDeletionNotice({
    required this.kind,
    required this.onChecked,
    required this.onCancel,
  });

  final SubscriptionDeletionNoticeKind kind;
  final ValueChanged<SubscriptionContinuation> onChecked;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isChecking = useState(false);
    final checked = useState<SubscriptionContinuation?>(null);
    // The message about a failed launch may cover the notice when the read is
    // done, and only the current route can close.
    final isCurrent = ModalRoute.isCurrentOf(context) ?? false;
    if (checked.value case final continuation? when isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => onChecked(continuation),
      );
    }
    return SubscriptionDeletionNoticeView(
      kind: kind,
      isChecking: isChecking.value,
      onManage: () => unawaited(_manage(context, ref)),
      onContinue: () async {
        isChecking.value = true;
        final continuation = await readSubscriptionContinuation(
          ProviderScope.containerOf(context, listen: false),
        );
        if (context.mounted) {
          checked.value = continuation;
        }
      },
      onCancel: onCancel,
    );
  }

  Future<void> _manage(BuildContext context, WidgetRef ref) async {
    final isLaunched = await launchesWithoutError(
      ref.read(externalUrlLauncherProvider),
      Uri.parse(
        _isAppStoreDevice
            ? 'https://apps.apple.com/account/subscriptions'
            : 'https://play.google.com/store/account/subscriptions',
      ),
    );
    if (isLaunched || !context.mounted) {
      return;
    }
    final translations =
        context.t.settings.account.subscriptionNotice.manageFailedDialog;
    await showMessageDialog(
      context,
      icon: Symbols.error_rounded,
      title: translations.title,
      message: _isAppStoreDevice
          ? translations.appStore
          : translations.googlePlay,
      confirmLabel: translations.confirm,
    );
  }
}
