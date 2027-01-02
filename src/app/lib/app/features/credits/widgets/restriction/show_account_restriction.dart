import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/account_status/account_rights_provider.dart';
import '../../../../core/account_status/current_account_status_provider.dart';
import '../../../../core/purchases/report/purchase_reporter_provider.dart';
import '../../../../core/purchases/subscription/purchases_account_provider.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/app_router_provider.dart';
import '../../../../ui_kit/components/dialogs/confirmation_dialog.dart';
import '../../../../ui_kit/components/sheets/overlay_route_settings.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/restriction/restricted_action.dart';
import '../../providers/account_restriction_open_provider.dart';
import '../../views/account_restriction_texts.dart';
import 'account_restriction_content.dart';

/// Whether the account may do [action]; if not, the hint opens.
bool ensureAccountMay(WidgetRef ref, RestrictedAction action) {
  final context = ref.context;
  final container = ProviderScope.containerOf(context, listen: false);
  if (_isAllowed(container, action)) {
    return true;
  }
  unawaited(
    showAccountRestriction(
      container,
      action,
      routeSettings: overlayRouteSettings(context, null),
    ),
  );
  return false;
}

/// Explains why [action] is not possible and leads to the subscription. Needs
/// no context, so it also works after the widget that tried [action] is gone.
/// Does nothing while such a hint is open.
///
/// Above a sheet or dialog, pass its [routeSettings], so that both close
/// together.
Future<void> showAccountRestriction(
  ProviderContainer container,
  RestrictedAction action, {
  RouteSettings? routeSettings,
}) async {
  final context = container.read(appRouterProvider).navigatorKey.currentContext;
  if (context == null || container.read(accountRestrictionOpenProvider)) {
    return;
  }
  final translations = context.t;
  final (:message, :actionLabel) = accountRestrictionContent(
    translations,
    container.read(currentAccountStatusProvider),
    container.read(purchaseReporterProvider),
  );
  final open = container.read(accountRestrictionOpenProvider.notifier)
    ..set(isOpen: true);
  final bool isConfirmed;
  try {
    isConfirmed = await showConfirmationDialog(
      context,
      icon: Symbols.card_membership_rounded,
      title: accountRestrictionTitle(translations, action),
      message: message,
      cancelLabel: translations.accountRestriction.close,
      confirmLabel: actionLabel,
      routeSettings: routeSettings,
    );
  } finally {
    open.set(isOpen: false);
  }
  if (isConfirmed) {
    openSubscription(container, action);
  }
}

/// Opens the paywall, or the credits page while a purchase waits or the
/// paywall is not available. Does nothing once the account may do [action].
void openSubscription(ProviderContainer container, RestrictedAction action) {
  final router = container.read(appRouterProvider);
  final navigator = router.navigatorKey.currentState;
  if (navigator == null || _isAllowed(container, action)) {
    return;
  }
  final PageRouteInfo<Object?> target =
      isPurchaseWaiting(container.read(purchaseReporterProvider)) ||
          !container.read(purchasesAccountProvider).isSdkUsable
      ? const CreditsRoute()
      : const PaywallRoute();
  // Under the new page nothing could close them anymore.
  closeAllOverlays(navigator);
  if (router.current.name != target.routeName) {
    unawaited(router.push(target));
  }
}

bool _isAllowed(ProviderContainer container, RestrictedAction action) {
  final rights = container.read(accountRightsProvider);
  return switch (action) {
    RestrictedAction.write => rights.mayWrite,
    RestrictedAction.share => rights.mayShare,
    RestrictedAction.takeOverOwnership => rights.mayTakeOverOwnership,
  };
}
