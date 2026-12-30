import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/ink_outset.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_motion.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_typography.dart';
import '../../models/sync_status/sync_status.dart';
import 'sync_status_appearance.dart';
import 'sync_status_text.dart';

/// Needs a [Material] ancestor for its ink response.
class SyncStatusLine extends StatelessWidget {
  const SyncStatusLine({
    required this.status,
    required this.waitingChangeCount,
    required this.checkedCount,
    required this.totalCount,
    required this.onTap,
    this.trailing,
    super.key,
  });

  final SyncStatus status;
  final int waitingChangeCount;
  final int checkedCount;
  final int totalCount;
  final VoidCallback onTap;

  /// A tap target of its own at the end of the line, as tall as the line. It
  /// keeps its width and brings the gap to the text.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final translations = context.t.shoppingList;
    final waitingTexts = translations.syncStatus.waiting;
    final title = syncStatusText(context.t, status).title;
    final counter = totalCount == 0
        ? null
        : translations.progress(checked: checkedCount, total: totalCount);
    final shownStatus = switch (status) {
      SyncStatus.waiting => waitingTexts.shortCount(n: waitingChangeCount),
      SyncStatus.offline || SyncStatus.failing || SyncStatus.postponed => title,
      SyncStatus.synced || SyncStatus.syncing => counter == null ? title : null,
    };
    final spokenStatus = status == SyncStatus.waiting
        ? waitingTexts.count(n: waitingChangeCount)
        : title;
    final hasLargeText =
        MediaQuery.textScalerOf(context).scale(1) >=
        AppTypography.stackedRowTextScale;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.screenMargin,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Semantics(
                container: true,
                button: true,
                label: [spokenStatus, ?counter].join(', '),
                hint: translations.syncStatus.openDetails,
                onTap: onTap,
                excludeSemantics: true,
                child: InkOutset(
                  child: InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                    child: Padding(
                      padding: InkOutset.contentPadding,
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: kMinInteractiveDimension,
                        ),
                        padding: const EdgeInsetsDirectional.symmetric(
                          vertical: AppSpacing.space8,
                        ),
                        child: Row(
                          // Large text needs the width, or a long word breaks inside.
                          spacing: hasLargeText
                              ? AppSpacing.space4
                              : AppSpacing.space8,
                          children: [
                            Icon(
                              status.symbol,
                              size: AppIconSize.small,
                              color: status.needsAttention
                                  ? colors.primaryText
                                  : colors.inkTertiary,
                            ),
                            Expanded(
                              child: TweenAnimationBuilder(
                                tween: ColorTween(
                                  end:
                                      totalCount > 0 &&
                                          checkedCount == totalCount
                                      ? colors.onTarget
                                      : colors.inkSecondary,
                                ),
                                duration: AppMotion.short(context),
                                curve: AppMotion.curve,
                                builder: (context, counterColor, _) =>
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          if (shownStatus != null)
                                            TextSpan(
                                              text: counter == null
                                                  ? shownStatus
                                                  : '$shownStatus · ',
                                            ),
                                          if (counter != null)
                                            TextSpan(
                                              text: counter,
                                              style: TextStyle(
                                                color: counterColor,
                                              ),
                                            ),
                                        ],
                                      ),
                                      style: TextTheme.of(context).labelLarge
                                          ?.copyWith(
                                            color: colors.inkSecondary,
                                          ),
                                      maxLines: hasLargeText ? null : 2,
                                      overflow: hasLargeText
                                          ? null
                                          : TextOverflow.ellipsis,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
