import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/compact_progress_indicator.dart';
import '../../../ui_kit/components/dialogs/dialog_frame.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../models/subscription_deletion_notice_kind.dart';

class SubscriptionDeletionNoticeView extends StatelessWidget {
  const SubscriptionDeletionNoticeView({
    required this.kind,
    required this.isChecking,
    required this.onManage,
    required this.onContinue,
    required this.onCancel,
    super.key,
  });

  final SubscriptionDeletionNoticeKind kind;
  final bool isChecking;
  final VoidCallback onManage;
  final VoidCallback onContinue;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.settings.account.subscriptionNotice;
    final (title, message, canManage) = switch (kind) {
      SubscriptionDeletionNoticeKind.appStoreOnThisDevice => (
        translations.title,
        translations.appStoreOnThisDevice,
        true,
      ),
      SubscriptionDeletionNoticeKind.appStoreElsewhere => (
        translations.title,
        translations.appStoreElsewhere,
        false,
      ),
      SubscriptionDeletionNoticeKind.googlePlayOnThisDevice => (
        translations.title,
        translations.googlePlayOnThisDevice,
        true,
      ),
      SubscriptionDeletionNoticeKind.googlePlayElsewhere => (
        translations.title,
        translations.googlePlayElsewhere,
        false,
      ),
      SubscriptionDeletionNoticeKind.bothWithAppStoreOnThisDevice => (
        translations.titleBoth,
        translations.bothWithAppStoreOnThisDevice,
        true,
      ),
      SubscriptionDeletionNoticeKind.bothWithGooglePlayOnThisDevice => (
        translations.titleBoth,
        translations.bothWithGooglePlayOnThisDevice,
        true,
      ),
      SubscriptionDeletionNoticeKind.undetermined => (
        translations.titleUndetermined,
        translations.undetermined,
        false,
      ),
    };
    final onContinuePressed = isChecking ? null : onContinue;
    final continueLabel = isChecking
        ? Semantics(
            liveRegion: true,
            child: CompactProgressIndicator(
              size: CompactProgressIndicatorSize.medium,
              semanticsLabel: translations.checking,
            ),
          )
        : Text(translations.continueToDeletion);
    return DialogFrame(
      icon: kind == SubscriptionDeletionNoticeKind.undetermined
          ? Symbols.help_rounded
          : Symbols.autorenew_rounded,
      title: title,
      message: message,
      primaryAction: canManage
          ? FilledButton(onPressed: onManage, child: Text(translations.manage))
          : FilledButton(onPressed: onContinuePressed, child: continueLabel),
      secondaryAction: canManage
          ? OutlinedButton(onPressed: onContinuePressed, child: continueLabel)
          : null,
      cancelLabel: translations.cancel,
      onCancel: onCancel,
    );
  }
}
