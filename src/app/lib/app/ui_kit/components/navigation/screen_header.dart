import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_haptics.dart';
import '../../foundations/app_spacing.dart';
import '../../foundations/app_symbols.dart';
import '../ink_outset.dart';

const _textGap = 2.0;
const _subtitleIconGap = 6.0;
const _subtitleIconSize = 15.0;
const _chevronSize = 22.0;
const _maximumAccessoryShare = 0.4;

/// A tappable title needs a [Material] ancestor for its ink response.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    required this.title,
    this.subtitle,
    this.subtitleIcon,
    this.onTitleTap,
    this.titleTapHint,
    this.onTitleLongPress,
    this.titleLongPressLabel,
    this.titleAccessory,
    this.trailing,
    this.hasBottomGap = true,
    super.key,
  }) : assert(
         (onTitleTap == null) == (titleTapHint == null),
         'onTitleTap and titleTapHint are given together',
       ),
       assert(
         (onTitleLongPress == null) == (titleLongPressLabel == null),
         'onTitleLongPress and titleLongPressLabel are given together',
       ),
       assert(
         onTitleLongPress == null || onTitleTap != null,
         'onTitleLongPress needs a tappable title',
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
  final VoidCallback? onTitleLongPress;

  /// Names the long press as a custom action for screen readers.
  final String? titleLongPressLabel;

  /// Stands right after the title and gets at most 0.4 of the width they
  /// share, so the title stays readable. It has to fit into that width.
  final Widget? titleAccessory;
  final Widget? trailing;

  /// Without it whatever follows needs its own space at its top and must not
  /// paint over the edge of [trailing].
  final bool hasBottomGap;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final colors = context.colors;
    final subtitle = this.subtitle;
    final subtitleIcon = this.subtitleIcon;
    final onTitleTap = this.onTitleTap;
    final titleAccessory = this.titleAccessory;
    final trailing = this.trailing;
    final titleText = Text(
      title,
      style: textTheme.titleLarge,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final titleArea = onTitleTap == null
        ? Semantics(header: true, child: titleText)
        : _TitleButton(
            title: title,
            hint: titleTapHint,
            onTap: onTitleTap,
            onLongPress: onTitleLongPress,
            longPressLabel: titleLongPressLabel,
            child: titleText,
          );
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        AppSpacing.screenMargin,
        AppSpacing.space8,
        AppSpacing.space8,
        hasBottomGap ? AppSpacing.space8 : 0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: _textGap,
              children: [
                if (titleAccessory == null)
                  titleArea
                else
                  LayoutBuilder(
                    builder: (context, constraints) => Row(
                      spacing: AppSpacing.space8,
                      children: [
                        Flexible(child: titleArea),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                constraints.maxWidth * _maximumAccessoryShare,
                          ),
                          child: titleAccessory,
                        ),
                      ],
                    ),
                  ),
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
    required this.onLongPress,
    required this.longPressLabel,
    required this.child,
  });

  final String title;
  final String? hint;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? longPressLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final onLongPress = this.onLongPress;
    final longPressLabel = this.longPressLabel;
    return Semantics(
      container: true,
      button: true,
      label: title,
      hint: hint,
      onTap: onTap,
      customSemanticsActions: onLongPress == null || longPressLabel == null
          ? null
          : {CustomSemanticsAction(label: longPressLabel): onLongPress},
      excludeSemantics: true,
      child: InkOutset(
        child: InkWell(
          enableFeedback: false,
          onTap: Feedback.wrapForTap(onTap, context),
          onLongPress: onLongPress == null
              ? null
              : () {
                  unawaited(AppHaptics.threshold());
                  onLongPress();
                },
          borderRadius: BorderRadius.circular(AppRadius.small),
          child: Padding(
            padding: InkOutset.contentPadding,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: kMinInteractiveDimension,
              ),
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
        ),
      ),
    );
  }
}
