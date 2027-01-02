import 'dart:async';

import 'package:app/app/core/api/failed_api_request_trace_id_provider.dart';
import 'package:app/app/core/authentication/signed_in_account_provider.dart';
import 'package:app/app/core/crash_reporting/crash_reporter_provider.dart';
import 'package:app/app/core/logging/talker_provider.dart';
import 'package:app/app/features/credits/models/credits_failure_reason.dart';
import 'package:app/app/features/credits/models/credits_state.dart';
import 'package:app/app/features/credits/providers/credits_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/authentication.dart';
import '../../../../helpers/fakes/crash_reporter.dart';
import '../../../../helpers/shopping_list/invitations.dart' show problem;
import '../credits_test_setup.dart';

// All amounts, prices and times are invented.
ResponseBody _credits({int balance = 4711, int price = 1337}) => jsonResponse({
  'balance': balance,
  'origin': 'own',
  'lots': <Object?>[],
  'period': null,
  'prices': [
    {'actionKind': 'refineShoppingListItem', 'price': price},
  ],
});

void main() {
  late CreditsTestApp app;

  setUp(() async {
    app = CreditsTestApp('/v1/credits');
    await app.setUp();
  });

  Future<void> open() async {
    app.container.listen(currentCreditsProvider, (_, _) {});
    await app.settle();
  }

  CreditsState current() => app.container.read(currentCreditsProvider);
  CreditsAvailable available() => current() as CreditsAvailable;
  int balance() => available().snapshot.credits.balance;

  Future<void> refresh() =>
      app.container.read(currentCreditsProvider.notifier).refresh();

  void answerWith(ResponseBody Function() body) =>
      app.answer = (_) async => body();

  test('after a restart without a network the stored credits are there, may be '
      'outdated and keep their time', () async {
    answerWith(_credits);
    await app.signInAs('a');
    await open();
    final fetchedAt = app.now;
    expect(available().mayBeOutdated, isFalse);
    app.container.dispose();

    app.now = app.now.add(const Duration(days: 1));
    app.answer = withoutNetwork;
    await app.start();
    await app.signInAs('a');
    await open();

    expect(balance(), 4711);
    expect(available().mayBeOutdated, isTrue);
    expect(available().snapshot.fetchedAt, fetchedAt);
  });

  test('stored credits count as current until the first request has a '
      'result', () async {
    answerWith(_credits);
    await app.signInAs('a');
    await open();
    app.container.dispose();

    final pending = Completer<ResponseBody>();
    app.answer = (_) => pending.future;
    await app.start();
    await app.signInAs('a');
    expect(current(), const CreditsUnread());
    await open();

    expect(balance(), 4711);
    expect(available().mayBeOutdated, isFalse);
  });

  for (final (description, answer, reason) in <(String, Answer, Object)>[
    ('no network', withoutNetwork, CreditsFailureReason.unanswered),
    ('a 503', unavailable, CreditsFailureReason.failed),
    (
      'an unreadable answer',
      (_) async => jsonResponse({'id': 'account'}),
      CreditsFailureReason.failed,
    ),
    (
      'a deleted account',
      (_) async => problem(410, 'account-gone'),
      CreditsFailureReason.failed,
    ),
  ]) {
    test('$description without credits names the reason, opens no error '
        'dialog and keeps the session', () async {
      final pending = Completer<void>();
      app.answer = (request) async {
        await pending.future;
        return answer(request);
      };
      await app.signInAs('a');
      await open();
      expect(current(), const CreditsLoading());

      pending.complete();
      await app.settle();

      expect(current(), CreditsUnavailable(reason as CreditsFailureReason));
      expect(app.container.read(failedApiRequestTraceIdProvider), isNull);
      expect(app.container.read(signedInAccountProvider), isNotNull);
    });
  }

  test(
    'another account does not see the credits of the previous one',
    () async {
      answerWith(_credits);
      await app.signInAs('a');
      await open();
      await app.signOut();
      expect(current(), const CreditsUnread());

      app.answer = withoutNetwork;
      await app.signInAs('b');

      expect(
        current(),
        const CreditsUnavailable(CreditsFailureReason.unanswered),
      );
    },
  );

  test('a changed price counts after the next request', () async {
    answerWith(_credits);
    await app.signInAs('a');
    await open();

    answerWith(() => _credits(price: 99));
    await refresh();

    expect(available().snapshot.credits.prices.single.price, 99);
  });

  for (final (description, nextAccount) in [
    ('another account', 'b'),
    ('the same account again', 'a'),
  ]) {
    test('an answer that arrives after signing in with $description changes '
        'neither the state nor the database', () async {
      final late = Completer<ResponseBody>();
      app.answer = (_) => late.future;
      await app.signInAs('a');
      await open();
      await app.signOut();
      app.answer = withoutNetwork;
      await app.signInAs(nextAccount);
      expect(app.requests, hasLength(2));

      late.complete(_credits());
      await app.settle();

      expect(
        current(),
        const CreditsUnavailable(CreditsFailureReason.unanswered),
      );
      expect(
        await app.database.select(app.database.creditSnapshots).get(),
        isEmpty,
      );
    });
  }

  test('a 503 makes known credits possibly outdated, a running request keeps '
      'that, and a success ends it', () async {
    answerWith(_credits);
    await app.signInAs('a');
    await open();
    app.answer = unavailable;
    await refresh();
    expect(balance(), 4711);
    expect(available().mayBeOutdated, isTrue);

    final pending = Completer<ResponseBody>();
    app.answer = (_) => pending.future;
    final refreshed = refresh();
    await app.settle();
    expect(available().mayBeOutdated, isTrue);

    pending.complete(_credits(balance: 12));
    await refreshed;
    expect(balance(), 12);
    expect(available().mayBeOutdated, isFalse);
  });

  test('a running request keeps current credits current', () async {
    answerWith(_credits);
    await app.signInAs('a');
    await open();

    app.answer = (_) => Completer<ResponseBody>().future;
    unawaited(refresh());
    await app.settle();

    expect(app.requests, hasLength(2));
    expect(available().mayBeOutdated, isFalse);
  });

  test('three triggers during a request lead to one more, and each waits for '
      'its result', () async {
    final answers = [Completer<ResponseBody>(), Completer<ResponseBody>()];
    app.answer = (_) => answers[app.requests.length - 1].future;
    await app.signInAs('a');
    await open();
    var completed = 0;
    for (var trigger = 0; trigger < 3; trigger++) {
      unawaited(refresh().then((_) => completed++));
    }
    await app.settle();
    expect(app.requests, hasLength(1));

    answers.first.complete(_credits(balance: 1));
    await app.settle();
    expect((app.requests.length, balance(), completed), (2, 1, 0));

    answers.last.complete(_credits(balance: 2));
    await app.settle();
    expect((app.requests.length, balance(), completed), (2, 2, 3));
  });

  test('the return to the app and of the network each send a request, the '
      'loss of the network none', () async {
    answerWith(_credits);
    await app.signInAs('a');
    await open();
    expect(app.requests, hasLength(1));

    await app.returnToForeground();
    expect(app.requests, hasLength(2));
    await app.setNetwork(isAvailable: false);
    expect(app.requests, hasLength(2));
    await app.setNetwork(isAvailable: true);
    expect(app.requests, hasLength(3));
  });

  test('a reported lack of a network keeps no request back', () async {
    await app.start(networkAvailable: false);
    answerWith(_credits);
    await app.signInAs('a');
    await open();

    expect(balance(), 4711);
  });

  test('without an account nothing is sent', () async {
    await open();
    await refresh();

    expect(current(), const CreditsUnread());
    expect(app.requests, isEmpty);
  });

  test(
    'neither the log nor a crash report contains balance or price',
    () async {
      answerWith(_credits);
      await app.signInAs('a');
      await open();
      await app.database.customStatement(
        'CREATE TRIGGER fail_write BEFORE INSERT ON credit_snapshots '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );
      await refresh();
      app.answer = unavailable;
      await refresh();

      final crashReporter =
          app.container.read(crashReporterProvider) as RecordingCrashReporter;
      final reported = [
        for (final entry in app.container.read(talkerProvider).history)
          '${entry.generateTextMessage()} ${entry.exception} ${entry.error}',
        ...crashReporter.calls,
      ].join('\n');
      expect(balance(), 4711);
      expect(reported, contains('/v1/credits 200'));
      expect(reported, contains('/v1/credits 503'));
      expect(reported, contains('SqliteException'));
      expect(reported, isNot(contains(RegExp(r'\b4711\b'))));
      expect(reported, isNot(contains(RegExp(r'\b1337\b'))));
    },
  );
}
