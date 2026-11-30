import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/router/app_router.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({required this.title, super.key});

  static const _padding = EdgeInsetsDirectional.fromSTEB(
    AppSpacing.screenMargin,
    AppSpacing.space8,
    AppSpacing.space8,
    AppSpacing.space8,
  );

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _padding,
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextTheme.of(context).titleLarge,
            overflow: TextOverflow.ellipsis,
          ),
        ),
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
