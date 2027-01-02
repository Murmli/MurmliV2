import 'package:app/app/features/credits/models/credit_history_state.dart';
import 'package:app/app/features/credits/models/credits.dart';
import 'package:app/app/features/credits/models/credits_failure_reason.dart';
import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:app/app/features/credits/views/credits_view.dart';
import 'package:app/app/features/credits/views/subscription/subscription_card.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../support/credits/sample_credits.dart';

Widget _page(
  BuildContext context,
  CreditsState state,
  CreditHistoryState history, {
  bool isRefundLocked = false,
}) => CreditsView(
  subscriptionCard: SubscriptionCard(
    state: sampleRunningSubscription,
    onSubscribe: () {},
    onManage: () {},
    onRetry: () {},
  ),
  state: state,
  fetchedAtLabel: context.t.relativeTime.yesterday(
    time: DateTime(2026, 5, 12, 14, 3),
  ),
  history: history,
  isRefundLocked: isRefundLocked,
  onBack: () {},
  onRefresh: () async {},
  onLoadOlderBookings: () {},
);

@widgetbook.UseCase(
  name: 'Default',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget defaultCreditsView(BuildContext context) =>
    _page(context, sampleCredits(), sampleCreditHistory());

@widgetbook.UseCase(
  name: 'Without a period',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget withoutPeriodCreditsView(BuildContext context) =>
    _page(context, sampleCredits(hasPeriod: false), emptyCreditHistory);

@widgetbook.UseCase(
  name: 'Balance of the family',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget familyCreditsView(BuildContext context) => _page(
  context,
  sampleCredits(origin: CreditsOrigin.payer),
  sampleCreditHistory(),
);

@widgetbook.UseCase(
  name: 'No credits',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget noCreditsView(BuildContext context) =>
    _page(context, sampleCredits(balance: 0), sampleCreditHistory());

@widgetbook.UseCase(
  name: 'Locked after a refund',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget refundLockedCreditsView(BuildContext context) => _page(
  context,
  sampleCredits(balance: 0),
  sampleCreditHistory(),
  isRefundLocked: true,
);

@widgetbook.UseCase(
  name: 'Outdated',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget outdatedCreditsView(BuildContext context) => _page(
  context,
  sampleCredits(mayBeOutdated: true),
  const CreditHistoryFailed(CreditsFailureReason.unanswered),
);

@widgetbook.UseCase(
  name: 'Loading',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget loadingCreditsView(BuildContext context) =>
    _page(context, const CreditsLoading(), const CreditHistoryLoading());

@widgetbook.UseCase(
  name: 'No connection',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget noConnectionCreditsView(BuildContext context) => _page(
  context,
  const CreditsUnavailable(CreditsFailureReason.unanswered),
  const CreditHistoryFailed(CreditsFailureReason.unanswered),
);

@widgetbook.UseCase(
  name: 'Server failure',
  type: CreditsView,
  path: '[Features]/Credits',
)
Widget serverFailureCreditsView(BuildContext context) => _page(
  context,
  const CreditsUnavailable(CreditsFailureReason.failed),
  const CreditHistoryFailed(CreditsFailureReason.failed),
);
