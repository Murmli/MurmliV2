import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/lists/placeholder_rows.dart';
import '../../../ui_kit/components/navigation/subpage_scaffold.dart';
import '../../../ui_kit/components/notices/inline_notice.dart';
import '../../../ui_kit/components/status_message.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../models/credit_expiration.dart';
import '../models/credit_history_state.dart';
import '../models/credits.dart';
import '../models/credits_failure_reason.dart';
import '../models/credits_state.dart';
import 'credit_balance_card.dart';
import 'credit_prices_card.dart';
import 'credit_validity_card.dart';
import 'history/credit_history_sliver.dart';

const _placeholderRowCount = 6;

class CreditsView extends HookWidget {
  const CreditsView({
    required this.subscriptionCard,
    required this.state,
    required this.fetchedAtLabel,
    required this.history,
    required this.isRefundLocked,
    required this.onBack,
    required this.onRefresh,
    required this.onLoadOlderBookings,
    super.key,
  });

  final Widget subscriptionCard;
  final CreditsState state;

  /// When the credits shown were fetched, `null` without any.
  final String? fetchedAtLabel;
  final CreditHistoryState history;
  final bool isRefundLocked;
  final VoidCallback onBack;
  final RefreshCallback onRefresh;
  final VoidCallback onLoadOlderBookings;

  @override
  Widget build(BuildContext context) {
    final texts = context.t.credits;
    final colors = context.colors;
    final refreshIndicator = useMemoized(GlobalKey<RefreshIndicatorState>.new);
    void retry() => unawaited(refreshIndicator.currentState?.show());
    return SubpageScaffold(
      title: texts.title,
      onBack: onBack,
      body: RefreshIndicator(
        key: refreshIndicator,
        onRefresh: onRefresh,
        color: colors.primary,
        backgroundColor: colors.surface,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.screenMargin,
                AppSpacing.space8,
                AppSpacing.screenMargin,
                AppSpacing.space4,
              ),
              sliver: SliverToBoxAdapter(child: subscriptionCard),
            ),
            ...switch (state) {
              CreditsUnread() || CreditsLoading() => [
                SliverPadding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: AppSpacing.screenMargin,
                    vertical: AppSpacing.space8,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Semantics(
                      liveRegion: true,
                      label: texts.loading,
                      child: const PlaceholderRows(count: _placeholderRowCount),
                    ),
                  ),
                ),
              ],
              CreditsUnavailable(:final reason) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: StatusMessage(
                    icon: Symbols.cloud_off_rounded,
                    title: switch (reason) {
                      CreditsFailureReason.unanswered =>
                        texts.errors.unansweredTitle,
                      CreditsFailureReason.failed => texts.errors.failedTitle,
                    },
                    hint: switch (reason) {
                      CreditsFailureReason.unanswered =>
                        texts.errors.unansweredCredits,
                      CreditsFailureReason.failed => texts.errors.failedHint,
                    },
                    actionLabel: texts.errors.retry,
                    onAction: retry,
                  ),
                ),
              ],
              CreditsAvailable(:final snapshot, :final mayBeOutdated) => [
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.screenMargin,
                    AppSpacing.space8,
                    AppSpacing.screenMargin,
                    AppSpacing.space8,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _CreditsSummary(
                      credits: snapshot.credits,
                      outdatedSince: mayBeOutdated ? fetchedAtLabel : null,
                      isRefundLocked: isRefundLocked,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsetsDirectional.only(
                    start: AppSpacing.screenMargin,
                    end: AppSpacing.screenMargin,
                    bottom:
                        MediaQuery.paddingOf(context).bottom +
                        AppSpacing.space32,
                  ),
                  sliver: CreditHistorySliver(
                    state: history,
                    isRefundLocked: isRefundLocked,
                    onLoadOlder: onLoadOlderBookings,
                    onRetry: retry,
                  ),
                ),
              ],
            },
          ],
        ),
      ),
    );
  }
}

class _CreditsSummary extends StatelessWidget {
  const _CreditsSummary({
    required this.credits,
    required this.outdatedSince,
    required this.isRefundLocked,
  });

  final Credits credits;

  /// `null` while the credits are up to date.
  final String? outdatedSince;
  final bool isRefundLocked;

  @override
  Widget build(BuildContext context) {
    final texts = context.t.credits;
    final Credits(:balance, :origin, :period, :prices) = credits;
    final expirations = creditExpirationsOf(credits);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.space12,
      children: [
        CreditBalanceCard(balance: balance, origin: origin),
        if (outdatedSince case final time?)
          InlineNotice(
            icon: Symbols.cloud_off_rounded,
            title: texts.outdated.title,
            message: texts.outdated.lastFetched(time: time),
            tone: InlineNoticeTone.info,
          ),
        if (isRefundLocked)
          InlineNotice(
            icon: Symbols.lock_rounded,
            title: texts.refundLocked.title,
            message: texts.refundLocked.hint,
            tone: InlineNoticeTone.info,
          )
        else if (balance <= 0)
          InlineNotice(
            icon: Symbols.hourglass_empty_rounded,
            title: texts.notCovered.title,
            message: texts.notCovered.hint,
            tone: InlineNoticeTone.info,
          ),
        if (period != null || expirations.isNotEmpty)
          CreditValidityCard(period: period, expirations: expirations),
        if (prices.isNotEmpty) CreditPricesCard(prices: prices),
        InlineNotice(
          icon: Symbols.group_rounded,
          title: texts.sharedLists.title,
          message: texts.sharedLists.hint,
          tone: InlineNoticeTone.info,
        ),
      ],
    );
  }
}
