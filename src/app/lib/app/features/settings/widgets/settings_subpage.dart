import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui_kit/components/navigation/subpage_header.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';

class SettingsSubpage extends StatelessWidget {
  const SettingsSubpage({
    required this.title,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.colors.background,
    body: Column(
      children: [
        SubpageHeader(
          title: title,
          onBack: () => unawaited(context.router.maybePop()),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.screenMargin,
              AppSpacing.space16,
              AppSpacing.screenMargin,
              AppSpacing.space32,
            ),
            children: children,
          ),
        ),
      ],
    ),
  );
}
