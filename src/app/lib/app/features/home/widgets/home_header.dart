import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/router/app_router.dart';
import '../../../ui_kit/components/navigation/screen_header.dart';
import '../../../ui_kit/components/round_icon_button.dart';
import '../../../ui_kit/foundations/app_symbols.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    required this.title,
    this.subtitle,
    this.onTitleTap,
    this.titleTapHint,
    this.onTitleLongPress,
    this.titleLongPressLabel,
    this.titleAccessory,
    this.trailing,
    this.hasBottomGap = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onTitleTap;
  final String? titleTapHint;
  final VoidCallback? onTitleLongPress;
  final String? titleLongPressLabel;
  final Widget? titleAccessory;

  /// Replaces the settings button, which every tab without its own trailing
  /// widget shows at the far right.
  final Widget? trailing;
  final bool hasBottomGap;

  @override
  Widget build(BuildContext context) => ScreenHeader(
    title: title,
    subtitle: subtitle,
    onTitleTap: onTitleTap,
    titleTapHint: titleTapHint,
    onTitleLongPress: onTitleLongPress,
    titleLongPressLabel: titleLongPressLabel,
    titleAccessory: titleAccessory,
    trailing:
        trailing ??
        RoundIconButton(
          icon: Symbols.settings_rounded,
          tooltip: context.t.home.settingsTooltip,
          onPressed: () =>
              unawaited(context.router.push(const SettingsRoute())),
        ),
    hasBottomGap: hasBottomGap,
  );
}
