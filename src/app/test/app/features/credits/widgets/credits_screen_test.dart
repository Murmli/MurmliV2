import 'dart:async';

import 'package:app/app/core/authentication/account.dart';
import 'package:app/app/core/router/app_router.dart';
import 'package:app/app/core/router/app_router_provider.dart';
import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/account_statuses.dart';
import '../../../../helpers/authentication.dart';
import '../../../../helpers/lifecycle.dart';
import '../../../../helpers/pump/pump_app.dart';
import '../../../../helpers/shopping_list/invitations.dart' show problem;
import '../credits_test_setup.dart';

void main() {
  final texts = AppLocale.de.buildSync().credits;
  late DateTime now;
  late int balance;
  late Answer answerCredits;
  late Answer answerBookings;
  late List<String?> requestedCursors;
  late int creditRequestCount;

  Future<ResponseBody> creditsAnswer(RequestOptions request) async =>
      jsonResponse({
        'balance': balance,
        'origin': 'own',
        'lots': const <Object?>[],
        'period': null,
        'prices': [
          {'actionKind': 'refineShoppingListItem', 'price': 3},
        ],
      });

  Map<String, Object?> page({
    required int count,
    required int amount,
    String? nextCursor,
  }) => {
    'bookings': [
      for (var index = 0; index < count; index++)
        {
          'kind': 'correction',
          'cause': null,
          'actionKind': null,
          'amount': amount,
          'bookedAt': 1764331260000,
        },
    ],
    'nextCursor': nextCursor,
  };

  setUp(() {
    now = DateTime(2026, 5, 6, 12, 30);
    balance = 12;
    requestedCursors = [];
    creditRequestCount = 0;
    answerCredits = creditsAnswer;
    answerBookings = (_) async => jsonResponse(page(count: 1, amount: 7));
  });

  Future<ProviderContainer> openPage(WidgetTester tester) async {
    final container = await pumpApp(
      tester,
      signedInAccount: const Account(id: 'account'),
      clock: Clock(() => now),
      respondFromApi: (request) async {
        switch (request.uri.path) {
          case '/v1/credits':
            creditRequestCount++;
            return answerCredits(request);
          case '/v1/credits/bookings':
            requestedCursors.add(request.uri.queryParameters['cursor']);
            return answerBookings(request);
          default:
            return respondAsApi(request);
        }
      },
    );
    unawaited(container.read(appRouterProvider).push(const CreditsRoute()));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> pullDown(WidgetTester tester) async {
    await tester.fling(
      find.text('Dein Kontostand'),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('pulling down fetches the credits and the first page of the '
      'history', (tester) async {
    await openPage(tester);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('+7'), findsOneWidget);
    expect(creditRequestCount, 1);

    balance = 5;
    answerBookings = (_) async => jsonResponse(page(count: 1, amount: 8));
    await pullDown(tester);

    expect(find.text('5'), findsOneWidget);
    expect(find.text('+8'), findsOneWidget);
    expect(find.text('+7'), findsNothing);
    expect(creditRequestCount, 2);
    expect(requestedCursors, [null, null]);
  });

  testWidgets('a lock that arrives while the page is open replaces the reason '
      'for unprocessed entries and keeps the bookings', (tester) async {
    balance = 0;
    final container = await openPage(tester);
    expect(find.text(texts.notCovered.title), findsOneWidget);
    expect(find.text(texts.refundLocked.title), findsNothing);

    await storeAccountStatus(tester, container, refundLockedStatus);
    expect(find.text(texts.refundLocked.title), findsOneWidget);
    expect(find.text(texts.notCovered.title), findsNothing);
    await tester.scrollUntilVisible(
      find.text('+7'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text(texts.refundLocked.history), findsOneWidget);
  });

  testWidgets('opening the page again fetches the credits and the history '
      'again', (tester) async {
    final container = await openPage(tester);
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Dein Kontostand'), findsNothing);
    expect(creditRequestCount, 1);

    unawaited(container.read(appRouterProvider).push(const CreditsRoute()));
    await tester.pumpAndSettle();
    expect(creditRequestCount, 2);
    expect(requestedCursors, [null, null]);
  });

  testWidgets('without a network the last credits stay with their time, the '
      'history gives way to a notice, and no dialog opens', (tester) async {
    await openPage(tester);
    now = now.add(const Duration(days: 1));
    answerCredits = withoutNetwork;
    answerBookings = withoutNetwork;
    await pullDown(tester);

    expect(find.text('12'), findsOneWidget);
    expect(find.text(texts.outdated.title), findsOneWidget);
    expect(find.text('Zuletzt geladen: gestern, 12:30'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(texts.errors.unansweredHistory),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('+7'), findsNothing);
    expect(find.byType(MessageDialog), findsNothing);
  });

  testWidgets('the time of outdated credits names the right day after a night '
      'offline, as soon as the app returns and after every refresh', (
    tester,
  ) async {
    await openPage(tester);
    answerCredits = withoutNetwork;
    await pullDown(tester);
    expect(find.text('Zuletzt geladen: heute, 12:30'), findsOneWidget);

    await changeLifecycleState(tester, AppLifecycleState.paused);
    now = now.add(const Duration(days: 1));
    final answer = Completer<ResponseBody>();
    answerCredits = (_) => answer.future;
    await changeLifecycleState(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Zuletzt geladen: gestern, 12:30'), findsOneWidget);

    now = now.add(const Duration(days: 1));
    answer.complete(ResponseBody.fromString('', 503));
    await tester.pumpAndSettle();
    expect(find.text('Zuletzt geladen: 06.05.2026, 12:30'), findsOneWidget);
  });

  testWidgets('trying again after a failed history brings the bookings', (
    tester,
  ) async {
    answerBookings = unavailable;
    await openPage(tester);
    expect(find.text('12'), findsOneWidget);

    answerBookings = (_) async => jsonResponse(page(count: 1, amount: 7));
    final retry = find.text(texts.errors.retry);
    await tester.scrollUntilVisible(
      retry,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(retry);
    await tester.pumpAndSettle();
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(find.text('+7'), findsOneWidget);
    expect(retry, findsNothing);
    expect(requestedCursors, [null, null]);
  });

  testWidgets('trying again after a failed first request brings the credits', (
    tester,
  ) async {
    answerCredits = unavailable;
    await openPage(tester);
    expect(find.text(texts.errors.failedTitle), findsOneWidget);
    expect(find.byType(MessageDialog), findsNothing);

    answerCredits = creditsAnswer;
    await tester.tap(find.text(texts.errors.retry));
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('scrolling to the end of the history loads the next page once', (
    tester,
  ) async {
    answerBookings = (request) async => jsonResponse(
      request.uri.queryParameters.containsKey('cursor')
          ? page(count: 1, amount: -9)
          : page(count: 50, amount: 7, nextCursor: 'older'),
    );
    await openPage(tester);
    expect(requestedCursors, [null]);

    await tester.scrollUntilVisible(
      find.text('−9'),
      600,
      scrollable: find.byType(Scrollable).last,
      maxScrolls: 100,
    );
    await tester.pumpAndSettle();
    expect(requestedCursors, [null, 'older']);
  });

  for (final (description, rejections, cursors, end) in [
    ('once loads the page after it', 1, [null, 'older', null, 'older'], '−9'),
    (
      'again and again waits for a tap',
      99,
      [null, 'older', null, 'older'],
      texts.history.loadOlder,
    ),
  ]) {
    testWidgets('a cursor rejected $description', (tester) async {
      var remainingRejections = rejections;
      answerBookings = (request) async {
        if (!request.uri.queryParameters.containsKey('cursor')) {
          return jsonResponse(page(count: 1, amount: 7, nextCursor: 'older'));
        }
        return remainingRejections-- > 0
            ? problem(400, 'invalid-request')
            : jsonResponse(page(count: 1, amount: -9));
      };
      await openPage(tester);

      await tester.scrollUntilVisible(
        find.text(end),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(requestedCursors, cursors);
    });
  }

  testWidgets('a failed next page loads again only on a tap', (tester) async {
    answerBookings = (request) async =>
        request.uri.queryParameters.containsKey('cursor')
        ? ResponseBody.fromString('', 503)
        : jsonResponse(page(count: 50, amount: 7, nextCursor: 'older'));
    await openPage(tester);
    expect(requestedCursors, [null]);

    final loadOlder = find.text(texts.history.loadOlder);
    final scrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      loadOlder,
      600,
      scrollable: scrollable,
      maxScrolls: 100,
    );
    await tester.pumpAndSettle();
    expect(requestedCursors, [null, 'older']);

    answerBookings = (_) async => jsonResponse(page(count: 1, amount: -9));
    await tester.ensureVisible(loadOlder);
    await tester.pumpAndSettle();
    await tester.tap(loadOlder);
    await tester.pumpAndSettle();
    expect(requestedCursors, [null, 'older', 'older']);
    expect(loadOlder, findsNothing);
    expect(find.text('−9'), findsOneWidget);
  });
}
