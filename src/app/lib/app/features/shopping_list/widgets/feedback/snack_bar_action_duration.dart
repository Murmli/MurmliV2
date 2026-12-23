import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/accessibility/accessibility_action_timeout_provider.dart';
import '../../models/writing/shopping_write_holds.dart';

/// [base], or longer when the system or assistive technology asks for more
/// time to reach the action.
Duration snackBarActionDuration(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  required Duration base,
}) {
  final minimum =
      ref.read(accessibilityActionTimeoutProvider) ??
      (MediaQuery.accessibleNavigationOf(messenger.context)
          ? longerDeletionUndoDuration
          : Duration.zero);
  return minimum > base ? minimum : base;
}
