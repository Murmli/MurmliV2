import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';

const _textGap = 2.0;
const _subtitleIconGap = 6.0;
const _subtitleIconSize = 15.0;
const _chevronSize = 22.0;

/// A tappable title needs a [Material] ancestor for its ink response.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    required this.title,
    this.subtitle,
    this.subtitleIcon,
    this.onTitleTap,
    this.titleTapHint,
    this.trailing,
    super.key,
  }) : assert(
         (onTitleTap == null) == (titleTapHint == null),
         'onTitleTap and titleTapHint are given together',
       ),
       assert(
         subtitleIcon == null || subtitle != null,
         'subtitleIcon needs a subtitle',
       );

  final String title;
  final String? subtitle;
  final IconData? subtitleIcon;
  final VoidCallback? onTitleTap;
  final String? titleTapHint;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final colors = context.colors;
    final subtitle = this.subtitle;
    final subtitleIcon = this.subtitleIcon;
    final onTitleTap = this.onTitleTap;
    final trailing = this.trailing;
    final titleText = Text(
      title,
      style: textTheme.titleLarge,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.screenMargin,
        AppSpacing.space8,
        AppSpacing.space8,
        AppSpacing.space8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: _textGap,
              children: [
                if (onTitleTap != null)
                  _TitleButton(
                    title: title,
                    hint: titleTapHint,
                    onTap: onTitleTap,
                    child: titleText,
                  )
                else
                  Semantics(header: true, child: titleText),
                if (subtitle != null)
                  Row(
                    spacing: _subtitleIconGap,
                    children: [
                      if (subtitleIcon != null)
                        ExcludeSemantics(
                          child: Icon(
                            subtitleIcon,
                            size: _subtitleIconSize,
                            color: colors.inkSecondary,
                          ),
                        ),
                      Flexible(
                        child: Text(
                          subtitle,
                          style: textTheme.labelLarge?.copyWith(
                            color: colors.inkSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _TitleButton extends StatelessWidget {
  const _TitleButton({
    required this.title,
    required this.hint,
    required this.onTap,
    required this.child,
  });

  final String title;
  final String? hint;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: title,
    hint: hint,
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.small),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: _textGap,
          children: [
            Flexible(child: child),
            Icon(
              Symbols.keyboard_arrow_down_rounded,
              size: _chevronSize,
              color: context.colors.inkSecondary,
            ),
          ],
        ),
      ),
    ),
  );
}
