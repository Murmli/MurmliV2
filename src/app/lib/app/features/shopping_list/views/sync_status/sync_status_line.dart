import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/ink_outset.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_motion.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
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
    super.key,
  });

  final SyncStatus status;
  final int waitingChangeCount;
  final int checkedCount;
  final int totalCount;
  final VoidCallback onTap;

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
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: AppSpacing.screenMargin,
      ),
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
                  spacing: AppSpacing.space8,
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
                          end: totalCount > 0 && checkedCount == totalCount
                              ? colors.onTarget
                              : colors.inkSecondary,
                        ),
                        duration: AppMotion.short(context),
                        curve: AppMotion.curve,
                        builder: (context, counterColor, _) => Text.rich(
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
                                  style: TextStyle(color: counterColor),
                                ),
                            ],
                          ),
                          style: TextTheme.of(context).labelLarge
                              ?.copyWith(color: colors.inkSecondary),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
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
    );
  }
}
