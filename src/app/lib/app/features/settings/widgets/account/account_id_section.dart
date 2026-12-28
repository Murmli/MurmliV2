import 'dart:async';

import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/authentication/signed_in_account_provider.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class AccountIdSection extends ConsumerWidget {
  const AccountIdSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountId = ref.watch(signedInAccountProvider)?.id;
    if (accountId == null) {
      return const SizedBox.shrink();
    }
    final translations = context.t.settings.account;
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.fingerprint_rounded,
          title: translations.accountId,
          subtitle: accountId,
          trailing: Icon(
            Symbols.content_copy_rounded,
            semanticLabel: translations.copyAccountId,
          ),
          onTap: () => unawaited(_copy(context, accountId)),
        ),
      ],
    );
  }

  Future<void> _copy(BuildContext context, String accountId) async {
    unawaited(AppHaptics.selection());
    await Clipboard.setData(ClipboardData(text: accountId));
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(context.t.settings.account.accountIdCopied)),
      );
  }
}
