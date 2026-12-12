import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/router/app_router.dart';
import '../../../ui_kit/components/navigation/screen_header.dart';
import '../../../ui_kit/components/round_icon_button.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    required this.title,
    this.subtitle,
    this.onTitleTap,
    this.titleTapHint,
    this.trailing,
    super.key,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onTitleTap;
  final String? titleTapHint;

  /// Replaces the settings button, which every tab without its own trailing
  /// widget shows at the far right.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ScreenHeader(
    title: title,
    subtitle: subtitle,
    onTitleTap: onTitleTap,
    titleTapHint: titleTapHint,
    trailing:
        trailing ??
        RoundIconButton(
          icon: Icons.settings_outlined,
          tooltip: context.t.home.settingsTooltip,
          onPressed: () =>
              unawaited(context.router.push(const SettingsRoute())),
        ),
  );
}
