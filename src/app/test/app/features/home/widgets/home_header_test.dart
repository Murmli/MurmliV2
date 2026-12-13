import 'package:app/app/features/home/widgets/home_header.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_view.dart';

void main() {
  final settingsTooltip = AppLocale.de.buildSync().home.settingsTooltip;

  group('HomeHeader', () {
    testWidgets('without a trailing widget it shows the settings button', (
      tester,
    ) async {
      await pumpView(tester, const HomeHeader(title: 'Rezepte'));

      expect(find.byTooltip(settingsTooltip), findsOneWidget);
    });

    testWidgets(
      'with a trailing widget it shows only that widget at the far right',
      (tester) async {
        await pumpView(
          tester,
          const HomeHeader(
            title: 'Rezepte',
            trailing: Icon(Symbols.star_rounded),
          ),
        );

        expect(find.byTooltip(settingsTooltip), findsNothing);
        expect(find.byIcon(Symbols.star_rounded), findsOneWidget);
      },
    );

    testWidgets('with a subtitle it shows the subtitle below the title', (
      tester,
    ) async {
      await pumpView(
        tester,
        const HomeHeader(title: 'Wocheneinkauf', subtitle: '2 offen'),
      );

      expect(find.text('Wocheneinkauf'), findsOneWidget);
      expect(find.text('2 offen'), findsOneWidget);
    });

    testWidgets('tapping a tappable title calls onTitleTap', (tester) async {
      var tapCount = 0;
      await pumpView(
        tester,
        HomeHeader(
          title: 'Wocheneinkauf',
          onTitleTap: () => tapCount++,
          titleTapHint: 'Liste wechseln',
        ),
      );

      await tester.tap(find.text('Wocheneinkauf'));

      expect(tapCount, 1);
    });
  });
}
