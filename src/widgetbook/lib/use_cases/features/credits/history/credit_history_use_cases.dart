import 'package:app/app/features/credits/models/credit_history_state.dart';
import 'package:app/app/features/credits/models/credits_failure_reason.dart';
import 'package:app/app/features/credits/views/history/credit_booking_entry.dart';
import 'package:app/app/features/credits/views/history/credit_history_sliver.dart';
import 'package:app/app/features/credits/views/history/older_credit_bookings_entry.dart';
import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../../support/credits/sample_credits.dart';

Widget _history(CreditHistoryState state, {bool isRefundLocked = false}) =>
    CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
          sliver: CreditHistorySliver(
            state: state,
            isRefundLocked: isRefundLocked,
            onLoadOlder: () {},
            onRetry: () {},
          ),
        ),
      ],
    );

@widgetbook.UseCase(
  name: 'Default',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget defaultCreditHistory(BuildContext context) =>
    _history(sampleCreditHistory());

@widgetbook.UseCase(
  name: 'Locked after a refund',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget refundLockedCreditHistory(BuildContext context) =>
    _history(sampleCreditHistory(), isRefundLocked: true);

@widgetbook.UseCase(
  name: 'More to load',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget moreToLoadCreditHistory(BuildContext context) =>
    _history(sampleCreditHistory(olderBookings: OlderCreditBookings.loading));

@widgetbook.UseCase(
  name: 'Next page failed',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget nextPageFailedCreditHistory(BuildContext context) =>
    _history(sampleCreditHistory(olderBookings: OlderCreditBookings.failed));

@widgetbook.UseCase(
  name: 'Empty',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget emptyCreditHistorySliver(BuildContext context) =>
    _history(emptyCreditHistory);

@widgetbook.UseCase(
  name: 'Loading',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget loadingCreditHistory(BuildContext context) =>
    _history(const CreditHistoryLoading());

@widgetbook.UseCase(
  name: 'No connection',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget noConnectionCreditHistory(BuildContext context) =>
    _history(const CreditHistoryFailed(CreditsFailureReason.unanswered));

@widgetbook.UseCase(
  name: 'Server failure',
  type: CreditHistorySliver,
  path: '[Features]/Credits/History',
)
Widget serverFailureCreditHistory(BuildContext context) =>
    _history(const CreditHistoryFailed(CreditsFailureReason.failed));

@widgetbook.UseCase(
  name: 'All kinds',
  type: CreditBookingEntry,
  path: '[Features]/Credits/History',
)
Widget allKindsCreditBookingEntry(BuildContext context) =>
    SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: CardGroup(
        children: [
          for (final booking in sampleCreditBookings)
            CreditBookingEntry(booking: booking),
        ],
      ),
    );

@widgetbook.UseCase(
  name: 'All states',
  type: OlderCreditBookingsEntry,
  path: '[Features]/Credits/History',
)
Widget allStatesOlderCreditBookingsEntry(BuildContext context) =>
    SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: CardGroup(
        children: [
          for (final olderBookings in const [
            OlderCreditBookings.available,
            OlderCreditBookings.loading,
            OlderCreditBookings.failed,
          ])
            OlderCreditBookingsEntry(
              olderBookings: olderBookings,
              onLoad: () {},
            ),
        ],
      ),
    );
