import 'package:app/app/ui_kit/components/brand_mark.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: BrandMark, path: '[Components]')
Widget defaultBrandMark(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: BrandMark(
      initial: context.t.app.logoInitial,
      wordmark: context.t.app.wordmark,
    ),
  ),
);
