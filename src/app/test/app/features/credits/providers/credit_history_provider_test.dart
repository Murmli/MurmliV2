import 'dart:async';

import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/features/credits/models/credit_booking.dart';
import 'package:app/app/features/credits/models/credit_history_state.dart';
import 'package:app/app/features/credits/models/credits_failure_reason.dart';
import 'package:app/app/features/credits/providers/credit_history_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../helpers/authentication.dart';
import '../../../../helpers/shopping_list/invitations.dart' show problem;
import '../credits_test_setup.dart';

// All amounts and times are invented. The amount tells the bookings apart.
ResponseBody _page(List<int> amounts, {String? nextCursor}) => jsonResponse({
  'bookings': [
    for (final amount in amounts)
      {
        'kind': 'correction',
        'cause': null,
        'actionKind': null,
        'amount': amount,
        'bookedAt': 1000,
      },
  ],
  'nextCursor': nextCursor,
});

void main() {
  const cursor = 'a+b/c=&d e';
  late CreditsTestApp app;
  late ProviderSubscription<CreditHistoryState> page;

  setUp(() async {
    app = CreditsTestApp('/v1/credits/bookings');
    await app.setUp();
  });

  Future<void> open() async {
    await app.signInAs('a');
    page = app.container.listen(creditHistoryProvider, (_, _) {});
    await app.settle();
  }

  CreditHistory history() => app.container.read(creditHistoryProvider.notifier);
  CreditHistoryLoaded loaded() => page.read() as CreditHistoryLoaded;
  List<int> amounts() => [
    for (final booking in loaded().bookings) booking.amount,
  ];
  List<String?> sentCursors() => [
    for (final request in app.requests) request.uri.queryParameters['cursor'],
  ];

  /// Answers the requests one after the other.
  void answerInTurn(List<Answer> answers) =>
      app.answer = (request) => answers[app.requests.length - 1](request);

  Answer answering(ResponseBody Function() body) =>
      (_) async => body();

  test('an expiry that raises the balance keeps its sign, and an unknown kind '
      'becomes unknown', () async {
    app.answer = answering(
      () => jsonResponse({
        'bookings': [
          {
            'kind': 'expiry',
            'cause': 'date',
            'actionKind': null,
            'amount': 7,
            'bookedAt': 2000,
          },
          {
            'kind': 'gift',
            'cause': null,
            'actionKind': null,
            'amount': 5,
            'bookedAt': 1000,
          },
        ],
        'nextCursor': null,
      }),
    );
    await open();

    expect(amounts(), [7, 5]);
    expect(
      [for (final booking in loaded().bookings) booking.kind],
      [CreditBookingKind.expiry, CreditBookingKind.unknown],
    );
  });

  test('the second page follows the first, the cursor is sent unchanged, and '
      'nothing is sent after the last page', () async {
    answerInTurn([
      answering(() => _page([4, 3], nextCursor: cursor)),
      answering(() => _page([2, 1])),
    ]);
    await open();
    expect(loaded().olderBookings, OlderCreditBookings.available);

    await history().loadOlder();
    expect(amounts(), [4, 3, 2, 1]);
    expect(loaded().olderBookings, OlderCreditBookings.none);

    await history().loadOlder();
    expect(sentCursors(), [null, cursor]);
  });

  test('two calls for the next page send one request', () async {
    final older = Completer<ResponseBody>();
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      (_) => older.future,
    ]);
    await open();

    unawaited(history().loadOlder());
    unawaited(history().loadOlder());
    await app.settle();
    expect(loaded().olderBookings, OlderCreditBookings.loading);
    older.complete(_page([1]));
    await app.settle();

    expect(app.requests, hasLength(2));
    expect(amounts(), [2, 1]);
  });

  test('a reload makes an older page still on its way worthless', () async {
    final older = Completer<ResponseBody>();
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      (_) => older.future,
      answering(() => _page([3, 2], nextCursor: cursor)),
    ]);
    await open();
    unawaited(history().loadOlder());
    await app.settle();
    await history().reload();

    older.complete(_page([1]));
    await app.settle();

    expect(amounts(), [3, 2]);
    expect(loaded().olderBookings, OlderCreditBookings.available);
  });

  test('an older page requested during a reload is not added to the new '
      'bookings', () async {
    final reloaded = Completer<ResponseBody>();
    final older = Completer<ResponseBody>();
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      (_) => reloaded.future,
      (_) => older.future,
    ]);
    await open();
    unawaited(history().reload());
    unawaited(history().loadOlder());
    await app.settle();

    reloaded.complete(_page([3, 2], nextCursor: cursor));
    await app.settle();
    older.complete(_page([1]));
    await app.settle();

    expect(amounts(), [3, 2]);
    expect(loaded().olderBookings, OlderCreditBookings.available);
  });

  test('a reload replaced by a later one completes with its result', () async {
    final answers = [Completer<ResponseBody>(), Completer<ResponseBody>()];
    answerInTurn([
      answering(() => _page([1])),
      (_) => answers.first.future,
      (_) => answers.last.future,
    ]);
    await open();
    var isCompleted = false;
    unawaited(history().reload().then((_) => isCompleted = true));
    unawaited(history().reload());
    await app.settle();

    answers.first.complete(_page([2]));
    await app.settle();
    expect((amounts().single, isCompleted), (1, false));

    answers.last.complete(_page([3]));
    await app.settle();
    expect((amounts().single, isCompleted), (3, true));
  });

  test('a failed second page keeps the first, and the next attempt adds '
      'it', () async {
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      unavailable,
      answering(() => _page([1])),
    ]);
    await open();

    await history().loadOlder();
    expect(amounts(), [2]);
    expect(loaded().olderBookings, OlderCreditBookings.failed);

    await history().loadOlder();
    expect(amounts(), [2, 1]);
    expect(sentCursors(), [null, cursor, cursor]);
  });

  test('a rejected cursor starts again with the first page', () async {
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      answering(() => problem(400, 'invalid-request')),
      answering(() => _page([3, 2])),
    ]);
    await open();

    await history().loadOlder();

    expect(sentCursors(), [null, cursor, null]);
    expect(amounts(), [3, 2]);
  });

  test('a cursor rejected again before an older page has loaded waits for the '
      'next attempt instead of starting again', () async {
    final rejected = answering(() => problem(400, 'invalid-request'));
    final firstPage = answering(() => _page([2], nextCursor: cursor));
    answerInTurn([
      firstPage,
      rejected,
      firstPage,
      rejected,
      answering(() => _page([1], nextCursor: cursor)),
      rejected,
      firstPage,
    ]);
    await open();
    await history().loadOlder();
    expect(loaded().olderBookings, OlderCreditBookings.available);

    await history().loadOlder();
    expect(sentCursors(), [null, cursor, null, cursor]);
    expect(loaded().olderBookings, OlderCreditBookings.failed);

    await history().loadOlder();
    expect(amounts(), [2, 1]);

    await history().loadOlder();
    expect(sentCursors().skip(4), [cursor, cursor, null]);
    expect(loaded().olderBookings, OlderCreditBookings.available);
  });

  test('after a reload by the person a rejected cursor may start again '
      'once more', () async {
    app.answer = (request) async =>
        request.uri.queryParameters.containsKey('cursor')
        ? problem(400, 'invalid-request')
        : _page([2], nextCursor: cursor);
    await open();
    await history().loadOlder();
    await history().loadOlder();
    expect(loaded().olderBookings, OlderCreditBookings.failed);

    await history().reload();
    await history().loadOlder();

    expect(sentCursors(), [null, cursor, null, cursor, null, cursor, null]);
    expect(loaded().olderBookings, OlderCreditBookings.available);
  });

  for (final (description, answer, reason) in [
    ('no network', withoutNetwork, CreditsFailureReason.unanswered),
    ('a 503', unavailable, CreditsFailureReason.failed),
  ]) {
    test('$description on the first page names the reason and opens no error '
        'dialog', () async {
      app.answer = answer;
      await open();

      expect(page.read(), CreditHistoryFailed(reason));
      expect(app.container.read(failedApiRequestTraceIdProvider), isNull);
    });
  }

  test('the return to the app loads from the first page, keeps the bookings '
      'until the answer and gives way to its failure', () async {
    final reloaded = Completer<ResponseBody>();
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      answering(() => _page([1])),
      (_) => reloaded.future,
    ]);
    await open();
    await history().loadOlder();

    await app.returnToForeground();
    expect(sentCursors(), [null, cursor, null]);
    expect(amounts(), [2, 1]);

    reloaded.complete(ResponseBody.fromString('', 503));
    await app.settle();
    expect(page.read(), const CreditHistoryFailed(CreditsFailureReason.failed));
  });

  test('the return of the network replaces the failure with one request, and '
      'reloads no bookings that are there', () async {
    answerInTurn([
      withoutNetwork,
      answering(() => _page([1])),
    ]);
    await open();
    await app.setNetwork(isAvailable: false);
    expect(app.requests, hasLength(1));

    await app.setNetwork(isAvailable: true);
    expect(app.requests, hasLength(2));
    expect(amounts(), [1]);

    await app.setNetwork(isAvailable: false);
    await app.setNetwork(isAvailable: true);
    expect(app.requests, hasLength(2));
  });

  test('the return of the network replaces a first request that is still '
      'waiting', () async {
    answerInTurn([
      (_) => Completer<ResponseBody>().future,
      answering(() => _page([1])),
    ]);
    await open();
    await app.setNetwork(isAvailable: false);

    await app.setNetwork(isAvailable: true);

    expect(amounts(), [1]);
  });

  test('another account starts without bookings, and a late answer for the '
      'previous one changes nothing', () async {
    final late = Completer<ResponseBody>();
    final pending = Completer<ResponseBody>();
    answerInTurn([
      answering(() => _page([2], nextCursor: cursor)),
      (_) => late.future,
      (_) => pending.future,
    ]);
    await open();
    unawaited(history().loadOlder());
    await app.settle();
    await app.signOut();
    expect(page.read(), const CreditHistoryLoading());
    await app.signInAs('b');

    late.complete(_page([1]));
    await app.settle();
    expect(page.read(), const CreditHistoryLoading());

    pending.complete(_page([9]));
    await app.settle();
    expect(amounts(), [9]);
  });

  test('the log contains neither amounts nor the cursor', () async {
    answerInTurn([
      answering(() => _page([4711], nextCursor: 'hidden-cursor')),
      answering(() => _page([1337])),
    ]);
    await open();
    await history().loadOlder();

    final log = app.container
        .read(talkerProvider)
        .history
        .map((entry) => entry.generateTextMessage())
        .join('\n');
    expect(log, contains('/v1/credits/bookings 200'));
    expect(log, isNot(contains(RegExp(r'\b4711\b'))));
    expect(log, isNot(contains(RegExp(r'\b1337\b'))));
    expect(log, isNot(contains('hidden')));
  });
}
