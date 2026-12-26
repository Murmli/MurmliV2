import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/account_profile/display_name_change_message.dart';
import '../../../../core/account_profile/known_account_profile_provider.dart';
import '../../../../core/network/network_available_provider.dart';
import '../../../../ui_kit/components/dialogs/async_text_input_dialog.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/text_badge.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class ChangeNameSection extends ConsumerWidget {
  const ChangeNameSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.account;
    final displayName = ref.watch(knownAccountProfileProvider)?.displayName;
    final isOffline = !ref.watch(networkAvailableProvider);
    final isEnabled = displayName != null && !isOffline;
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.badge_rounded,
          title: translations.changeName,
          subtitle: displayName ?? translations.nameUnknown,
          isEnabled: isEnabled,
          trailing: isOffline
              ? ExcludeSemantics(
                  child: TextBadge(label: translations.changeNameOffline),
                )
              : null,
          semanticsValue: isOffline ? translations.changeNameOfflineHint : null,
          onTap: isEnabled
              ? () => unawaited(_changeName(context, ref, displayName))
              : null,
        ),
      ],
    );
  }

  Future<void> _changeName(
    BuildContext context,
    WidgetRef ref,
    String displayName,
  ) {
    final translations = context.t;
    final dialog = translations.settings.account.changeNameDialog;
    final profile = ref.read(knownAccountProfileProvider.notifier);
    return showAsyncTextInputDialog(
      context,
      title: dialog.title,
      label: translations.displayName.label,
      confirmLabel: dialog.confirm,
      cancelLabel: dialog.cancel,
      initialText: displayName,
      maxLength: maxDisplayNameLength,
      onSubmit: (name) async => displayNameChangeMessage(
        translations,
        await profile.changeDisplayName(name),
      ),
    );
  }
}
