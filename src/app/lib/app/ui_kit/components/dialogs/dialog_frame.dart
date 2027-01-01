import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';
import '../../foundations/themes/buttons/compact_filled_button_theme.dart';
import '../../foundations/themes/buttons/compact_outlined_button_theme.dart';
import '../../foundations/themes/buttons/compact_text_button_theme.dart';
import '../icon_tile.dart';

enum DialogTone { brand, destructive }

class DialogFrame extends StatelessWidget {
  const DialogFrame({
    required this.title,
    required this.primaryAction,
    this.secondaryAction,
    this.icon,
    this.tone = DialogTone.brand,
    this.message,
    this.content,
    this.cancelLabel,
    this.onCancel,
    super.key,
  }) : assert(
         cancelLabel != null || onCancel == null,
         'onCancel needs a cancelLabel',
       );

  final IconData? icon;
  final DialogTone tone;
  final String title;
  final String? message;
  final Widget? content;
  final Widget primaryAction;
  final Widget? secondaryAction;
  final String? cancelLabel;

  /// Without it the action behind [cancelLabel] is disabled.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final icon = this.icon;
    final message = this.message;
    final content = this.content;
    final secondaryAction = this.secondaryAction;
    final cancelLabel = this.cancelLabel;
    final destructive = tone == DialogTone.destructive;
    return Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
        child: Semantics(
          scopesRoute: true,
          explicitChildNodes: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.space12,
            children: [
              if (icon != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconTile(
                    icon: icon,
                    size: IconTileSize.medium,
                    tone: destructive
                        ? IconTileTone.destructive
                        : IconTileTone.brand,
                  ),
                ),
              Semantics(
                header: true,
                namesRoute: true,
                child: Text(title, style: AppTypography.dialogTitle),
              ),
              if (message != null)
                Text(
                  message,
                  style: textTheme.bodyMedium!.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ?content,
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  top: AppSpacing.space8,
                ),
                child: FilledButtonTheme(
                  data: buildCompactFilledButtonTheme(
                    context,
                    isDestructive: destructive,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.space8,
                    children: [
                      primaryAction,
                      if (secondaryAction != null)
                        OutlinedButtonTheme(
                          data: buildCompactOutlinedButtonTheme(context),
                          child: secondaryAction,
                        ),
                      if (cancelLabel != null)
                        TextButton(
                          style: buildCompactTextButtonTheme(context).style,
                          onPressed: onCancel,
                          child: Text(cancelLabel),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
