import 'package:app/app/ui_kit/components/navigation/subpage_header.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SubpageHeader', () {
    testWidgets('tapping the back button calls onBack once', (tester) async {
      var backCount = 0;
      await pumpComponent(
        tester,
        SubpageHeader(title: 'Einstellungen', onBack: () => backCount++),
      );

      final localizations = MaterialLocalizations.of(
        tester.element(find.byType(SubpageHeader)),
      );
      await tester.tap(find.byTooltip(localizations.backButtonTooltip));
      await tester.pump();

      expect(backCount, 1);
    });

    testWidgets('the title is announced as a header', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        SubpageHeader(title: 'Einstellungen', onBack: () {}),
      );

      expect(
        tester.getSemantics(find.text('Einstellungen')),
        isSemantics(label: 'Einstellungen', isHeader: true),
      );
      semanticsHandle.dispose();
    });

    testWidgets('the back button ends a gap before the end of the header', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        SubpageHeader(title: 'Einstellungen', onBack: () {}),
      );

      expect(
        tester.getBottomLeft(find.byType(SubpageHeader)).dy -
            tester.getBottomLeft(find.byType(RoundIconButton)).dy,
        AppSpacing.space8,
      );
    });
  });
}
