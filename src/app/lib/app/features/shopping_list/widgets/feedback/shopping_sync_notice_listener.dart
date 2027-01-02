import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/router/overlay_open_provider.dart';
import '../../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../credits/models/restriction/restricted_action.dart';
import '../../../credits/widgets/restriction/show_account_restriction.dart';
import '../../models/notices/pending_sync_notices.dart';
import '../../providers/notices/shopping_sync_notices_provider.dart';
import '../../views/lists/shopping_list_name.dart';
import 'snack_bar_action_duration.dart';

const _explainedNoticeDuration = Duration(seconds: 10);

/// Shows the notices of the sync as snack bars. They queue behind the visible
/// one, which may still offer an undo, and are dismissed only once visible and
/// not covered by a sheet, dialog or menu.
class ShoppingSyncNoticeListener extends ConsumerWidget {
  const ShoppingSyncNoticeListener({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(shoppingSyncNoticesProvider, (_, pending) {
      if (pending == const PendingSyncNotices()) {
        return;
      }
      // The provider may notify during a build, which cannot show snack bars.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          unawaited(_showNotices(context, ref));
        }
      });
    });
    return child;
  }

  Future<void> _showNotices(BuildContext context, WidgetRef ref) async {
    final notices = ref.read(shoppingSyncNoticesProvider.notifier);
    final mayWriteAgain =
        ref.read(shoppingSyncNoticesProvider).isRejectedForAccount &&
        await notices.accountMayWriteAgain();
    if (!context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    // Outlives this widget, unlike its ref.
    final container = ProviderScope.containerOf(context, listen: false);
    VoidCallback settleOnce(List<int> noticeIds) {
      var isSettled = false;
      return () {
        // Every scaffold below the messenger reports the same snack bar.
        if (isSettled) {
          return;
        }
        isSettled = true;
        if (container.read(overlayOpenProvider)) {
          messenger.removeCurrentSnackBar();
          notices.giveBack(noticeIds);
        } else {
          unawaited(notices.dismiss(noticeIds));
        }
      };
    }

    // After the await: nothing is pending anymore if a sheet has opened or the
    // app has left the foreground meanwhile.
    final pending = notices.take();
    if (pending.removedListNames.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _removedListsMessage(context.t, pending.removedListNames),
          ),
          onVisible: settleOnce(pending.removedListNoticeIds),
        ),
      );
    }
    if (pending.unappliedChangeNoticeIds.isEmpty) {
      return;
    }
    final translations = context.t.shoppingList.unappliedChanges;
    final onVisible = settleOnce(pending.unappliedChangeNoticeIds);
    final (message, explain) = switch (pending) {
      PendingSyncNotices(isRejectedForAccount: true) when !mayWriteAgain => (
        translations.accountMayNotWrite,
        () => showAccountRestriction(container, RestrictedAction.write),
      ),
      PendingSyncNotices(isClockAhead: true) => (
        translations.clockAhead,
        () => _showClockDialog(context),
      ),
      _ => (translations.general, null),
    };
    messenger.showSnackBar(
      explain == null
          ? SnackBar(content: Text(message), onVisible: onVisible)
          : SnackBar(
              duration: snackBarActionDuration(
                ref,
                messenger,
                base: _explainedNoticeDuration,
              ),
              persist: false,
              content: Text(message),
              action: SnackBarAction(
                label: translations.more,
                onPressed: () {
                  if (context.mounted) {
                    unawaited(explain());
                  }
                },
              ),
              onVisible: onVisible,
            ),
    );
  }
}

String _removedListsMessage(Translations translations, List<String> names) {
  final lists = translations.shoppingList.lists;
  final displayNames = [
    for (final name in names) shoppingListDisplayName(translations, name),
  ];
  return displayNames.length == 1
      ? lists.unavailable(name: displayNames.single)
      : lists.severalUnavailable(names: displayNames.join(', '));
}

Future<void> _showClockDialog(BuildContext context) {
  final translations = context.t.shoppingList.unappliedChanges.clockDialog;
  return showMessageDialog(
    context,
    icon: Symbols.schedule_rounded,
    title: translations.title,
    message: translations.message,
    confirmLabel: translations.confirm,
  );
}
