import 'package:app/app/features/credits/models/credit_action_kind.dart';
import 'package:app/app/features/credits/models/credit_booking.dart';
import 'package:app/app/features/credits/models/credit_history_state.dart';
import 'package:app/app/features/credits/models/credit_snapshot.dart';
import 'package:app/app/features/credits/models/credits.dart';
import 'package:app/app/features/credits/models/credits_failure_reason.dart';
import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:app/app/features/credits/views/credits_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_view.dart';

void main() {
  final texts = AppLocale.de.buildSync().credits;
  final endsAt = DateTime(2026, 6, 1, 12);
  const emptyHistory = CreditHistoryLoaded(
    bookings: [],
    olderBookings: OlderCreditBookings.none,
  );

  setUpAll(() => initializeDateFormatting('de'));

  Future<void> pump(
    WidgetTester tester,
    CreditsState state, {
    CreditHistoryState history = emptyHistory,
    bool isRefundLocked = false,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 2000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpView(
      tester,
      CreditsView(
        subscriptionCard: const Text('subscription card'),
        state: state,
        fetchedAtLabel: 'gestern, 14:03',
        history: history,
        isRefundLocked: isRefundLocked,
        onBack: () {},
        onRefresh: () async {},
        onLoadOlderBookings: () {},
      ),
    );
  }

  CreditsAvailable available({
    int balance = 12,
    CreditsOrigin origin = CreditsOrigin.own,
    List<CreditLot> lots = const [],
    CreditPeriod? period,
    bool mayBeOutdated = false,
  }) => CreditsAvailable(
    CreditSnapshot(
      credits: Credits(
        balance: balance,
        origin: origin,
        lots: lots,
        period: period,
        prices: const [
          CreditPrice(
            actionKind: CreditActionKind.refineShoppingListItem,
            price: 3,
          ),
          CreditPrice(actionKind: CreditActionKind.unknown, price: 4),
        ],
      ),
      fetchedAt: DateTime.utc(2026, 5, 6),
    ),
    mayBeOutdated: mayBeOutdated,
  );

  testWidgets('only credits that may be outdated say so with their time', (
    tester,
  ) async {
    await pump(tester, available());
    expect(find.text(texts.outdated.title), findsNothing);

    await pump(tester, available(mayBeOutdated: true));
    expect(find.text(texts.outdated.title), findsOneWidget);
    expect(find.textContaining('gestern, 14:03'), findsOneWidget);
  });

  testWidgets(
    'the subscription card stands above the content in every state of '
    'the credits',
    (tester) async {
      for (final (state, content) in [
        (available(), texts.balance.own),
        (
          const CreditsUnavailable(CreditsFailureReason.failed),
          texts.errors.failedTitle,
        ),
      ]) {
        await pump(tester, state);
        expect(
          tester.getBottomLeft(find.text('subscription card')).dy,
          lessThan(tester.getTopLeft(find.text(content)).dy),
        );
      }
      await pump(tester, const CreditsLoading());
      expect(find.text('subscription card'), findsOneWidget);
    },
  );

  testWidgets('without credits the message below the card fills the rest of '
      'the page, so nothing scrolls', (tester) async {
    await pump(tester, const CreditsUnavailable(CreditsFailureReason.failed));
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;

    expect(position.maxScrollExtent, 0);
  });

  test('the title names the subscription and the credits', () async {
    final english = await AppLocale.en.build();

    expect(texts.title, 'Abo und Credits');
    expect(english.credits.title, 'Subscription and credits');
  });

  testWidgets('a period shows its quota and end, without one both are missing '
      'and no text mentions a missing subscription', (tester) async {
    await pump(
      tester,
      available(period: CreditPeriod(quota: 8, endsAt: endsAt)),
    );
    expect(find.text(texts.validity.quota), findsOneWidget);
    expect(find.textContaining('01.06.2026'), findsOneWidget);

    await pump(tester, available());
    expect(find.text(texts.validity.section), findsNothing);
    expect(find.text(texts.validity.quota), findsNothing);
    expect(find.textContaining('Abo'), findsOneWidget);
    expect(find.text(texts.title), findsOneWidget);
  });

  testWidgets('the reason for unprocessed entries shows only at a balance of 0 '
      'or below, the sentence on shared lists always', (tester) async {
    for (final (balance, showsReason) in [
      (0, true),
      (-4, true),
      (2, false),
      (12, false),
    ]) {
      await pump(tester, available(balance: balance));
      expect(
        find.text(texts.notCovered.title),
        showsReason ? findsOneWidget : findsNothing,
        reason: '$balance',
      );
      expect(find.text(texts.sharedLists.hint), findsOneWidget);
    }
  });

  testWidgets('a lock after a refund says so at any balance, in place of the '
      'reason for unprocessed entries', (tester) async {
    for (final balance in [0, 12]) {
      await pump(tester, available(balance: balance), isRefundLocked: true);
      expect(find.text(texts.refundLocked.title), findsOneWidget);
      expect(find.text(texts.refundLocked.hint), findsOneWidget);
      expect(find.text(texts.notCovered.title), findsNothing);
    }

    await pump(tester, available(balance: 0));
    expect(find.text(texts.refundLocked.title), findsNothing);
    expect(find.text(texts.refundLocked.history), findsNothing);
  });

  testWidgets('a locked account still sees its bookings, below the note on the '
      'lock', (tester) async {
    await pump(
      tester,
      available(),
      isRefundLocked: true,
      history: CreditHistoryLoaded(
        olderBookings: OlderCreditBookings.none,
        bookings: [
          CreditBooking(
            kind: CreditBookingKind.correction,
            cause: null,
            actionKind: null,
            amount: 7,
            bookedAt: endsAt,
          ),
        ],
      ),
    );

    expect(
      tester.getBottomLeft(find.text(texts.refundLocked.history)).dy,
      lessThan(tester.getTopLeft(find.text('+7')).dy),
    );
  });

  testWidgets('credits that expire show with their date, at a balance of 0 '
      'nothing expires', (tester) async {
    final lots = [
      CreditLot(remaining: 9, expiresAt: endsAt),
      const CreditLot(remaining: -2, expiresAt: null),
    ];
    await pump(tester, available(balance: 7, lots: lots));
    expect(find.text(texts.validity.expiry), findsOneWidget);
    expect(find.text('9'), findsNothing);

    await pump(tester, available(balance: 0, lots: lots));
    expect(find.text(texts.validity.expiry), findsNothing);
  });

  testWidgets('the origin says whose balance it is', (tester) async {
    for (final (origin, label) in [
      (CreditsOrigin.own, 'Dein Kontostand'),
      (CreditsOrigin.payer, 'Kontostand deiner Familie'),
      (CreditsOrigin.unknown, 'Verfügbare Credits'),
    ]) {
      await pump(tester, available(origin: origin));
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('every price names its function, an unknown one in general', (
    tester,
  ) async {
    await pump(tester, available());
    expect(find.text(texts.actions.refineShoppingListItem), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text(texts.actions.other), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
  });

  testWidgets('without credits the page loads, and after a failure it gives '
      'the reason', (tester) async {
    final handle = tester.ensureSemantics();
    for (final state in const [CreditsUnread(), CreditsLoading()]) {
      await pump(tester, state);
      expect(find.semantics.byLabel(texts.loading), findsOne);
      expect(find.text(texts.errors.unansweredTitle), findsNothing);
      expect(find.text(texts.errors.failedTitle), findsNothing);
    }

    await pump(
      tester,
      const CreditsUnavailable(CreditsFailureReason.unanswered),
    );
    expect(find.text(texts.errors.unansweredTitle), findsOneWidget);
    expect(find.text(texts.errors.failedTitle), findsNothing);

    await pump(tester, const CreditsUnavailable(CreditsFailureReason.failed));
    expect(find.text(texts.errors.failedTitle), findsOneWidget);
    expect(find.text(texts.errors.unansweredTitle), findsNothing);
    handle.dispose();
  });

  testWidgets('an empty history has its own text', (tester) async {
    await pump(tester, available());
    expect(find.text(texts.history.empty), findsOneWidget);
  });

  testWidgets('screen readers hear the balance and every booking in one piece '
      'with the direction in words', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(
      tester,
      available(balance: -4),
      history: CreditHistoryLoaded(
        olderBookings: OlderCreditBookings.none,
        bookings: [
          CreditBooking(
            kind: CreditBookingKind.debit,
            cause: null,
            actionKind: CreditActionKind.refineShoppingListItem,
            amount: -3,
            bookedAt: endsAt,
          ),
          CreditBooking(
            kind: CreditBookingKind.expiry,
            cause: CreditExpiryCause.date,
            actionKind: null,
            amount: 1,
            bookedAt: endsAt,
          ),
        ],
      ),
    );

    expect(
      find.semantics.byLabel('Dein Kontostand, minus 4 Credits'),
      findsOne,
    );
    expect(
      find.semantics.byLabel(
        RegExp('^KI-Bearbeitung eines Eintrags, 3 Credits abgezogen, '),
      ),
      findsOne,
    );
    expect(
      find.semantics.byLabel(RegExp('^Verfall, 1 Credit gutgeschrieben, ')),
      findsOne,
    );
    handle.dispose();
  });

  testWidgets('320 wide with the largest text everything fits, with every '
      'amount below its title', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(
      tester,
      available(
        balance: 12345,
        lots: [CreditLot(remaining: 9, expiresAt: endsAt)],
        period: CreditPeriod(quota: 8, endsAt: endsAt),
        mayBeOutdated: true,
      ),
      history: CreditHistoryLoaded(
        olderBookings: OlderCreditBookings.none,
        bookings: [
          CreditBooking(
            kind: CreditBookingKind.correction,
            cause: null,
            actionKind: null,
            amount: 7,
            bookedAt: endsAt,
          ),
        ],
      ),
    );
    tester.view.physicalSize = const Size(320, 9000);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('12.345')).right, lessThanOrEqualTo(320));
    for (final (title, amount) in [
      (texts.validity.quota, '8'),
      (texts.validity.expiry, '9'),
      (texts.actions.refineShoppingListItem, '3'),
      (texts.history.kinds.correction, '+7'),
    ]) {
      expect(
        tester
            .getTopLeft(
              find.textContaining(RegExp('^${RegExp.escape(amount)}(\n|\$)')),
            )
            .dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text(title)).dy),
        reason: title,
      );
    }
  });
}
