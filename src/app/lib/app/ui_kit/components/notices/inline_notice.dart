import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';

enum InlineNoticeTone {
  success;

  Color iconColor(AppColors colors) => switch (this) {
    InlineNoticeTone.success => colors.onTarget,
  };
}

class InlineNotice extends StatelessWidget {
  const InlineNotice({
    required this.icon,
    required this.title,
    this.message,
    this.tone = InlineNoticeTone.success,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? message;
  final InlineNoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = Theme.of(context).textTheme;
    final message = this.message;
    return MergeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppRadius.listGroup),
          boxShadow: colors.cardShadow,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 24, color: tone.iconColor(colors)),
              const SizedBox(width: AppSpacing.space12),
              Expanded(
                child: Column(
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
      ),
    );
  }
}
