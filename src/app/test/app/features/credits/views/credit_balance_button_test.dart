import 'package:app/app/features/credits/models/credits_failure_reason.dart';
import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:app/app/features/credits/views/credit_balance_button.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_view.dart';
import '../credits_test_setup.dart';

void main() {
  Future<void> pumpButton(
    WidgetTester tester,
    CreditsState state, {
    VoidCallback? onTap,
  }) => pumpView(
    tester,
    Align(
      child: CreditBalanceButton(state: state, onTap: onTap ?? () {}),
    ),
  );

  testWidgets('without credits only the bolt shows, and the button still '
      'works', (tester) async {
    for (final state in const [
      CreditsUnread(),
      CreditsLoading(),
      CreditsUnavailable(CreditsFailureReason.unanswered),
    ]) {
      var taps = 0;
      await pumpButton(tester, state, onTap: () => taps++);

      expect(find.byIcon(Symbols.bolt_rounded), findsOneWidget);
      expect(find.byType(Text), findsNothing);
      await tester.tap(find.byType(CreditBalanceButton));
      expect(taps, 1);
    }
  });

  testWidgets('a balance of zero and below shows as a number', (tester) async {
    for (final (balance, text) in [(0, '0'), (-4, '−4'), (1234, '1.234')]) {
      await pumpButton(tester, availableCredits(balance: balance));
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('screen readers hear the balance as a button, and that it may be '
      'outdated only when it may', (tester) async {
    final handle = tester.ensureSemantics();
    for (final (state, label) in [
      (const CreditsLoading(), 'Credits'),
      (availableCredits(balance: 12), '12 Credits'),
      (
        availableCredits(balance: 12, mayBeOutdated: true),
        '12 Credits, Der Stand kann veraltet sein',
      ),
      (availableCredits(balance: -4), 'minus 4 Credits'),
    ]) {
      await pumpButton(tester, state);
      expect(
        find.semantics.byLabel(label),
        isSemantics(
          label: label,
          hint: 'Kontostand, Preise und Verlauf anzeigen',
          isButton: true,
          hasTapAction: true,
        ),
      );
    }
    handle.dispose();
  });

  testWidgets('an outdated balance changes the color of the number, never the '
      'bolt', (tester) async {
    (Color?, Color?) colors(String text) => (
      tester.widget<Text>(find.text(text)).style?.color,
      tester.widget<Icon>(find.byType(Icon)).color,
    );
    await pumpButton(tester, availableCredits(balance: 12));
    final (number, bolt) = colors('12');

    await pumpButton(tester, availableCredits(balance: 0, mayBeOutdated: true));
    final (outdatedNumber, outdatedBolt) = colors('0');

    expect(outdatedNumber, isNot(number));
    expect(outdatedBolt, bolt);
  });

  testWidgets('it takes taps on an area of at least 48 x 48', (tester) async {
    var taps = 0;
    await pumpButton(tester, const CreditsLoading(), onTap: () => taps++);
    final button = tester.getRect(find.byType(CreditBalanceButton));

    expect(button.width, greaterThanOrEqualTo(kMinInteractiveDimension));
    expect(button.height, greaterThanOrEqualTo(kMinInteractiveDimension));
    await tester.tapAt(button.topLeft + const Offset(1, 1));
    await tester.tapAt(button.bottomRight - const Offset(1, 1));
    expect(taps, 2);
  });
}
