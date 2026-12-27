import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/account_profile/display_name_change_message.dart';
import '../../../core/account_profile/display_name_change_result.dart';
import '../../../core/account_profile/known_account_profile_provider.dart';
import '../../../core/network/network_available_provider.dart';
import '../../../core/router/app_router.dart';
import '../../../ui_kit/hooks/use_text_submission.dart';
import '../../settings/providers/account_actions_provider.dart';
import '../../settings/widgets/account/sign_out.dart';
import '../views/display_name_step_view.dart';

class DisplayNameStep extends HookConsumerWidget {
  const DisplayNameStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = useTextEditingController(
      text: ref.read(knownAccountProfileProvider)?.displayName,
    );
    useListenable(controller);
    final isSignOutOffered = useState(false);

    void showHome() =>
        unawaited(context.router.replaceAll([const HomeRoute()]));

    final submission = useTextSubmission((name) async {
      final result = await ref
          .read(knownAccountProfileProvider.notifier)
          .changeDisplayName(name);
      if (!context.mounted) {
        return null;
      }
      final isConfirmed =
          ref.read(knownAccountProfileProvider)?.displayNameConfirmed ?? false;
      switch (result) {
        case DisplayNameChanged():
        case _ when isConfirmed:
          showHome();
          return null;
        case DisplayNameChangeUnanswered() || DisplayNameChangeFailed():
          isSignOutOffered.value = true;
        case DisplayNameInvalid() || DisplayNameChangeLimitReached():
          break;
      }
      return displayNameChangeMessage(context.t, result);
    });

    ref.listen(knownAccountProfileProvider, (_, profile) {
      final isConfirmedElsewhere =
          (profile?.displayNameConfirmed ?? false) && !submission.isSubmitting;
      if (isConfirmedElsewhere) {
        showHome();
      }
    });

    final name = controller.text.trim();
    final isSigningOut = ref.watch(accountActionsProvider) != null;
    final canSubmit =
        name.isNotEmpty && !submission.isSubmitting && !isSigningOut;
    return DisplayNameStepView(
      controller: controller,
      maxLength: maxDisplayNameLength,
      isSubmitting: submission.isSubmitting,
      errorText: submission.errorText,
      onChanged: (_) => submission.clearError(),
      onSubmit: canSubmit ? () => submission.submit(name) : null,
      onContinueOffline: ref.watch(networkAvailableProvider) ? null : showHome,
      onSignOut: isSignOutOffered.value && !isSigningOut
          ? () => unawaited(signOut(context, ref))
          : null,
    );
  }
}
