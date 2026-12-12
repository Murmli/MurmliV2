import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

enum InlineNoticeTone {
  success,
  info;

  Color iconColor(AppColors colors) => switch (this) {
    InlineNoticeTone.success => colors.onTarget,
    InlineNoticeTone.info => colors.primaryText,
  };

  Color surfaceColor(AppColors colors) => switch (this) {
    InlineNoticeTone.success => colors.surface,
    InlineNoticeTone.info => colors.surfaceSecondary,
  };

  List<BoxShadow>? shadows(AppColors colors) => switch (this) {
    InlineNoticeTone.success => colors.cardShadow,
    InlineNoticeTone.info => null,
  };
}

class InlineNotice extends StatelessWidget {
  const InlineNotice({
    required this.icon,
    required this.title,
    this.message,
    this.tone = InlineNoticeTone.success,
    this.isLiveRegion = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;
  final InlineNoticeTone tone;

  /// Makes the screen reader announce the notice when it appears. Off by
  /// default, because a notice that is part of the screen from the start must
  /// not interrupt the reader.
  final bool isLiveRegion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final message = this.message;
    Widget notice = DecoratedBox(
      decoration: BoxDecoration(
        color: tone.surfaceColor(colors),
        borderRadius: BorderRadius.circular(AppRadius.large),
        boxShadow: tone.shadows(colors),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(AppSpacing.space16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: AppIconSize.medium, color: tone.iconColor(colors)),
            const SizedBox(width: AppSpacing.space12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.ink,
                    ),
                  ),
                  if (message != null)
                    Text(
                      message,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.inkSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (isLiveRegion) {
      notice = Semantics(liveRegion: true, child: notice);
    }
    return MergeSemantics(child: notice);
  }
}
