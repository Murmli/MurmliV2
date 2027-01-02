import 'package:app/app/features/credits/models/subscription/subscription_card_state.dart';
import 'package:app/app/features/credits/views/subscription/subscription_card.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../../support/credits/sample_credits.dart';

Widget _card(SubscriptionCardState state) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: SubscriptionCard(
    state: state,
    onSubscribe: () {},
    onManage: () {},
    onRetry: () {},
  ),
);

@widgetbook.UseCase(
  name: 'No subscription',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget noneSubscriptionCard(BuildContext context) =>
    _card(const SubscriptionCardNone());

@widgetbook.UseCase(
  name: 'Active',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget activeSubscriptionCard(BuildContext context) =>
    _card(sampleRunningSubscription);

@widgetbook.UseCase(
  name: 'Active without a date',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget activeWithoutDateSubscriptionCard(BuildContext context) => _card(
  const SubscriptionCardRunning(isCancelled: false, endsOrRenewsAt: null),
);

@widgetbook.UseCase(
  name: 'Cancelled',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget cancelledSubscriptionCard(BuildContext context) =>
    _card(sampleRunningSubscription.copyWith(isCancelled: true));

@widgetbook.UseCase(
  name: 'Loading',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget loadingSubscriptionCard(BuildContext context) =>
    _card(const SubscriptionCardLoading());

@widgetbook.UseCase(
  name: 'Unavailable',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget unavailableSubscriptionCard(BuildContext context) =>
    _card(const SubscriptionCardUnavailable());

@widgetbook.UseCase(
  name: 'Confirming a purchase',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget confirmingSubscriptionCard(BuildContext context) =>
    _card(const SubscriptionCardConfirming());

@widgetbook.UseCase(
  name: 'Confirmation takes longer',
  type: SubscriptionCard,
  path: '[Features]/Credits/Subscription',
)
Widget takesLongerSubscriptionCard(BuildContext context) =>
    _card(const SubscriptionCardTakesLonger());
