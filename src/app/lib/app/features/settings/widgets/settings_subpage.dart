import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui_kit/components/navigation/subpage_scaffold.dart';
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
  Widget build(BuildContext context) => SubpageScaffold(
    title: title,
    onBack: () => unawaited(context.router.maybePop()),
    body: ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.screenMargin,
        AppSpacing.space16,
        AppSpacing.screenMargin,
        AppSpacing.space32,
      ),
      children: children,
    ),
  );
}
