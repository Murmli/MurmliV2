import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/notices/pending_sync_notices.dart';
import '../../providers/notices/shopping_sync_notices_provider.dart';
import '../../views/lists/shopping_list_name.dart';
import 'snack_bar_action_duration.dart';

const _clockNoticeDuration = Duration(seconds: 10);

/// Shows the notices of the sync as snack bars. They queue behind the visible
/// one, which may still offer an undo, and are dismissed only once visible.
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
          _showNotices(context, ref);
        }
      });
    });
    return child;
  }

  void _showNotices(BuildContext context, WidgetRef ref) {
    final notices = ref.read(shoppingSyncNoticesProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final pending = notices.take();
    if (pending.removedListNames.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _removedListsMessage(context.t, pending.removedListNames),
          ),
          onVisible: () =>
              unawaited(notices.dismiss(pending.removedListNoticeIds)),
        ),
      );
    }
    if (pending.unappliedChangeNoticeIds.isEmpty) {
      return;
    }
    final translations = context.t.shoppingList.unappliedChanges;
    void dismiss() =>
        unawaited(notices.dismiss(pending.unappliedChangeNoticeIds));
    messenger.showSnackBar(
      pending.isClockAhead
          ? SnackBar(
              duration: snackBarActionDuration(
                ref,
                messenger,
                base: _clockNoticeDuration,
              ),
              persist: false,
              content: Text(translations.clockAhead),
              action: SnackBarAction(
                label: translations.more,
                onPressed: () {
                  if (context.mounted) {
                    unawaited(_showClockDialog(context));
                  }
                },
              ),
              onVisible: dismiss,
            )
          : SnackBar(content: Text(translations.general), onVisible: dismiss),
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
