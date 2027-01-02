import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/lists/placeholder_rows.dart';
import '../../../../ui_kit/components/lists/section_label.dart';
import '../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../ui_kit/components/sections/card_sliver.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/credit_booking.dart';
import '../../models/credit_history_state.dart';
import '../../models/credits_failure_reason.dart';
import 'credit_booking_entry.dart';
import 'older_credit_bookings_entry.dart';

const _placeholderRowCount = 3;

class CreditHistorySliver extends StatelessWidget {
  const CreditHistorySliver({
    required this.state,
    required this.isRefundLocked,
    required this.onLoadOlder,
    required this.onRetry,
    super.key,
  });

  final CreditHistoryState state;
  final bool isRefundLocked;
  final VoidCallback onLoadOlder;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final texts = context.t.credits;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.space4,
              end: AppSpacing.space4,
              bottom: AppSpacing.space4,
            ),
            child: SectionLabel(text: texts.history.section),
          ),
        ),
        if (isRefundLocked)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: AppSpacing.space4,
                end: AppSpacing.space4,
                bottom: AppSpacing.space8,
              ),
              child: Text(
                texts.refundLocked.history,
                style: TextTheme.of(context).bodyMedium
                    ?.copyWith(color: context.colors.inkSecondary),
              ),
            ),
          ),
        switch (state) {
          CreditHistoryLoading() => SliverToBoxAdapter(
            child: Semantics(
              liveRegion: true,
              label: texts.history.loading,
              child: const PlaceholderRows(count: _placeholderRowCount),
            ),
          ),
          CreditHistoryFailed(:final reason) => SliverToBoxAdapter(
            child: InlineNotice(
              icon: Symbols.cloud_off_rounded,
              title: switch (reason) {
                CreditsFailureReason.unanswered => texts.errors.unansweredTitle,
                CreditsFailureReason.failed => texts.errors.failedTitle,
              },
              message: switch (reason) {
                CreditsFailureReason.unanswered =>
                  texts.errors.unansweredHistory,
                CreditsFailureReason.failed => texts.errors.failedHint,
              },
              tone: InlineNoticeTone.info,
              actionLabel: texts.errors.retry,
              onAction: onRetry,
            ),
          ),
          CreditHistoryLoaded(bookings: []) => SliverToBoxAdapter(
            child: CardGroup(
              children: [
                ListEntry(
                  icon: Symbols.receipt_long_rounded,
                  title: texts.history.empty,
                ),
              ],
            ),
          ),
          CreditHistoryLoaded(:final bookings, :final olderBookings) =>
            _BookingsSliver(
              bookings: bookings,
              olderBookings: olderBookings,
              onLoadOlder: onLoadOlder,
            ),
        },
      ],
    );
  }
}

class _BookingsSliver extends StatelessWidget {
  const _BookingsSliver({
    required this.bookings,
    required this.olderBookings,
    required this.onLoadOlder,
  });

  final List<CreditBooking> bookings;
  final OlderCreditBookings olderBookings;
  final VoidCallback onLoadOlder;

  @override
  Widget build(BuildContext context) => CardSliver(
    variant: CardSliverVariant.elevated,
    inset: CardSliverInset.flush,
    sliver: SliverList.separated(
      itemCount:
          bookings.length + (olderBookings == OlderCreditBookings.none ? 0 : 1),
      separatorBuilder: (context, index) => const Divider(
        indent: AppSpacing.space16,
        endIndent: AppSpacing.space16,
      ),
      itemBuilder: (context, index) => Material(
        type: MaterialType.transparency,
        child: index < bookings.length
            ? CreditBookingEntry(booking: bookings[index])
            : OlderCreditBookingsEntry(
                olderBookings: olderBookings,
                onLoad: onLoadOlder,
              ),
      ),
    ),
  );
}
