import 'package:app/app/features/credits/models/subscription/subscription_card_state.dart';
import 'package:app/app/features/credits/views/subscription/subscription_card.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

void main() {
  final texts = AppLocale.de.buildSync().credits.subscription.card;
  final endsAt = DateTime(2027, 1, 9, 12).toUtc();

  setUpAll(() => initializeDateFormatting('de'));

  Future<List<String>> pumpCard(
    WidgetTester tester,
    SubscriptionCardState state,
  ) async {
    final taps = <String>[];
    await pumpView(
      tester,
      SingleChildScrollView(
        child: SubscriptionCard(
          state: state,
          onSubscribe: () => taps.add('subscribe'),
          onManage: () => taps.add('manage'),
          onRetry: () => taps.add('retry'),
        ),
      ),
    );
    return taps;
  }

  for (final (state, title, hint, taps, hasChevron) in [
    (
      const SubscriptionCardTakesLonger(),
      texts.takesLonger.title,
      texts.takesLonger.hint,
      ['manage'],
      true,
    ),
    (
      const SubscriptionCardConfirming(),
      texts.confirming.title,
      texts.confirming.hint,
      <String>[],
      false,
    ),
    (
      const SubscriptionCardUnavailable(),
      texts.unavailable.title,
      texts.unavailable.hint,
      ['retry'],
      false,
    ),
    (const SubscriptionCardLoading(), texts.loading, null, <String>[], false),
    (
      SubscriptionCardRunning(isCancelled: true, endsOrRenewsAt: endsAt),
      'Abo gekündigt',
      'Läuft bis 09.01.2027',
      ['manage'],
      true,
    ),
    (
      SubscriptionCardRunning(isCancelled: false, endsOrRenewsAt: endsAt),
      'Abo aktiv',
      'Verlängert sich am 09.01.2027',
      ['manage'],
      true,
    ),
    (
      const SubscriptionCardRunning(isCancelled: false, endsOrRenewsAt: null),
      'Abo aktiv',
      null,
      ['manage'],
      true,
    ),
    (const SubscriptionCardNone(), 'Kein Abo', null, ['subscribe'], true),
  ]) {
    testWidgets('$title${hint == null ? '' : ', $hint'} leads to '
        '${taps.isEmpty ? 'nothing' : taps.single}', (tester) async {
      final handle = tester.ensureSemantics();
      final recordedTaps = await pumpCard(tester, state);

      expect(
        tester.widgetList<Text>(find.byType(Text)).map((text) => text.data),
        [title, ?hint],
      );
      expect(
        find.byIcon(Symbols.chevron_right_rounded),
        hasChevron ? findsOneWidget : findsNothing,
      );
      expect(
        tester.getSemantics(find.text(title)),
        isSemantics(
          label: [title, ?hint].join('\n'),
          isLiveRegion: true,
          hasTapAction: taps.isNotEmpty,
        ),
      );
      await tester.tap(find.text(title));
      expect(recordedTaps, taps);
      handle.dispose();
    });
  }

  testWidgets('320 wide with the largest text every state fits', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final state in [
      const SubscriptionCardTakesLonger(),
      const SubscriptionCardConfirming(),
      const SubscriptionCardUnavailable(),
      const SubscriptionCardLoading(),
      SubscriptionCardRunning(isCancelled: false, endsOrRenewsAt: endsAt),
      const SubscriptionCardNone(),
    ]) {
      await pumpCard(tester, state);
      expect(tester.takeException(), isNull, reason: '$state');
    }
  });
}
