import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    required this.title,
    this.subtitle,
    this.onTitleTap,
    this.titleTapHint,
    this.trailing,
    this.padding = const EdgeInsetsDirectional.fromSTEB(
      AppSpacing.screenMargin,
      AppSpacing.space8,
      AppSpacing.space8,
      AppSpacing.space8,
    ),
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Makes the title a button with a chevron, announced with [titleTapHint].
  final VoidCallback? onTitleTap;
  final String? titleTapHint;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final textTheme = TextTheme.of(context);
    final titleText = Text(
      title,
      style: textTheme.titleLarge,
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: [
                if (onTitleTap case final onTitleTap?)
                  _TitleButton(
                    title: title,
                    hint: titleTapHint,
                    onTap: onTitleTap,
                    child: titleText,
                  )
                else
                  titleText,
                if (subtitle case final subtitle?)
                  Text(
                    subtitle,
                    style: textTheme.labelLarge!.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.colors.inkSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          trailing ??
              IconButton(
                tooltip: context.t.home.settingsTooltip,
                icon: Icon(
                  Icons.settings_outlined,
                  color: context.colors.inkSecondary,
                ),
                onPressed: () =>
                    unawaited(context.router.push(const SettingsRoute())),
              ),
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
      borderRadius: BorderRadius.circular(AppRadius.iconTile),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Flexible(child: child),
            const Icon(Icons.keyboard_arrow_down, size: 26),
          ],
        ),
      ),
    ),
  );
}
