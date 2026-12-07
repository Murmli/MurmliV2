import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/router/app_router.dart';
import '../../../ui_kit/components/navigation/screen_header.dart';
import '../../../ui_kit/foundations/app_colors.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) => ScreenHeader(
    title: title,
    trailing: IconButton(
      tooltip: context.t.home.settingsTooltip,
      icon: Icon(Icons.settings_outlined, color: context.colors.inkSecondary),
      onPressed: () => unawaited(context.router.push(const SettingsRoute())),
    ),
  );
}
