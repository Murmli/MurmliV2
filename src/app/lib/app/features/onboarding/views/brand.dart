import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/brand_mark.dart';

class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = context.t.app;
    return BrandMark(
      initial: translations.logoInitial,
      wordmark: translations.wordmark,
    );
  }
}
