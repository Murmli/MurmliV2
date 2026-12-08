import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_typography.dart';
import '../icon_tile.dart';

enum DialogTone { brand, destructive }

const _actionButtonSize = Size.fromHeight(48);

TextStyle _actionButtonTextStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium!
        .copyWith(fontWeight: FontWeight.w700);

FilledButtonThemeData actionFilledButtonTheme(
  BuildContext context, {
  bool isDestructive = false,
}) {
  final colors = context.colors;
  return FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: _actionButtonSize,
      textStyle: _actionButtonTextStyle(context),
      backgroundColor: isDestructive ? colors.categoryRed : null,
      foregroundColor: isDestructive ? colors.surface : null,
    ).merge(Theme.of(context).filledButtonTheme.style),
  );
}

OutlinedButtonThemeData actionOutlinedButtonTheme(BuildContext context) =>
    OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: _actionButtonSize,
        textStyle: _actionButtonTextStyle(context),
      ),
    );

class DialogFrame extends StatelessWidget {
  const DialogFrame({
    required this.title,
    required this.primaryAction,
    this.icon,
    this.tone = DialogTone.brand,
    this.message,
    this.content,
    this.cancelLabel,
    this.onCancel,
    super.key,
  }) : assert(
         (cancelLabel == null) == (onCancel == null),
         'cancelLabel and onCancel are given together',
       );

  final IconData? icon;
  final DialogTone tone;
  final String title;
  final String? message;
  final Widget? content;
  final Widget primaryAction;
  final String? cancelLabel;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final icon = this.icon;
    final message = this.message;
    final content = this.content;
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
                  data: actionFilledButtonTheme(
                    context,
                    isDestructive: destructive,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.space8,
                    children: [
                      primaryAction,
                      if (cancelLabel != null)
                        OutlinedButton(
                          style: actionOutlinedButtonTheme(context).style,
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
