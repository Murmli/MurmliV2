import 'package:material_ui/material_ui.dart';

import '../foundations/app_colors.dart';
import '../foundations/app_spacing.dart';
import '../foundations/themes/buttons/compact_filled_button_theme.dart';
import 'icon_tile.dart';
import 'text_badge.dart';

class StatusMessage extends StatelessWidget {
  const StatusMessage({
    required this.icon,
    required this.title,
    this.hint,
    this.badgeLabel,
    this.actionLabel,
    this.onAction,
    super.key,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'actionLabel and onAction are given together',
       );

  final IconData icon;
  final String title;
  final String? hint;
  final String? badgeLabel;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final hint = this.hint;
    final badgeLabel = this.badgeLabel;
    final actionLabel = this.actionLabel;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconTile(icon: icon, size: IconTileSize.large),
            const SizedBox(height: AppSpacing.space16),
            Text(
              title,
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (hint != null) ...[
              const SizedBox(height: AppSpacing.space4),
              Text(
                hint,
                style: textTheme.bodyMedium?.copyWith(
                  color: context.colors.inkSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (badgeLabel != null) ...[
              const SizedBox(height: AppSpacing.space12),
              TextBadge(label: badgeLabel),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: AppSpacing.space24),
              FilledButtonTheme(
                data: buildCompactFilledButtonTheme(context),
                child: FilledButton(
                  onPressed: onAction,
                  child: Text(actionLabel),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
