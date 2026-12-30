import 'package:app/app/features/onboarding/views/brand.dart';
import 'package:app/app/features/onboarding/views/feature_card.dart';
import 'package:app/app/features/onboarding/views/feature_grid.dart';
import 'package:app/app/features/onboarding/views/start_credits_chip.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _padded(Widget child) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: child,
);

@widgetbook.UseCase(name: 'Default', type: Brand, path: '[Features]/Onboarding')
Widget defaultBrand(BuildContext context) => _padded(
  const Align(alignment: AlignmentDirectional.topStart, child: Brand()),
);

@widgetbook.UseCase(
  name: 'Default',
  type: FeatureCard,
  path: '[Features]/Onboarding',
)
Widget defaultFeatureCard(BuildContext context) => _padded(const FeatureCard());

@widgetbook.UseCase(
  name: 'Default',
  type: FeatureGrid,
  path: '[Features]/Onboarding',
)
Widget defaultFeatureGrid(BuildContext context) => _padded(const FeatureGrid());

@widgetbook.UseCase(
  name: 'Default',
  type: StartCreditsChip,
  path: '[Features]/Onboarding',
)
Widget defaultStartCreditsChip(BuildContext context) =>
    _padded(const StartCreditsChip());
