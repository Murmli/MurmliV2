import 'package:app/app/ui_kit/components/tiles/feature_tile.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _tileWidth = 170.0;

@widgetbook.UseCase(
  name: 'Default',
  type: FeatureTile,
  path: '[Components]/Tiles',
)
Widget defaultFeatureTile(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: SizedBox(
      width: _tileWidth,
      child: FeatureTile(
        icon: Symbols.shopping_cart_rounded,
        title: context.knobs.string(
          label: 'Title',
          initialValue: context.t.onboarding.features.shopping.title,
        ),
      ),
    ),
  ),
);
