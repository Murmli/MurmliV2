import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'open_exchanges.dart';

void main() {
  late OpenExchanges exchanges;

  setUp(() => exchanges = OpenExchanges());

  Completer<void> open(String deviceName) {
    final answer = Completer<void>();
    unawaited(
      exchanges.track(deviceName, () => answer.future).catchError((_) {}),
    );
    return answer;
  }

  test('untilNoneOf_OpenExchangesOfTwoDevices_WaitsForItsOwn', () async {
    final first = open('device a');
    final second = open('device a');
    open('device b');
    var isAtRest = false;
    final rest = exchanges.untilNoneOf('device a').then((_) => isAtRest = true);

    expect(exchanges.countOf('device a'), 2);
    first.complete();
    await pumpEventQueue();
    expect(exchanges.countOf('device a'), 1);
    expect(isAtRest, isFalse);

    second.complete();
    await rest;
    expect(exchanges.countOf('device a'), 0);
    expect(exchanges.countOf('device b'), 1);
  });

  test('untilNoneOf_FailedExchange_CountsAsEnded', () async {
    final answer = open('device a');
    final rest = exchanges.untilNoneOf('device a');

    answer.completeError(StateError('no answer'));

    await expectLater(rest, completes);
  });

  test('takeOverlap_TwoDevicesOpenAtOnce_IsReportedOnce', () {
    open('device a');
    open('device b');

    expect(exchanges.takeOverlap(), isTrue);
    expect(exchanges.takeOverlap(), isFalse);
  });

  test('takeOverlap_DevicesOneAfterTheOther_IsNone', () async {
    for (final deviceName in ['device a', 'device b']) {
      open(deviceName).complete();
      await exchanges.untilNoneOf(deviceName);
    }
    open('device a');
    open('device a');

    expect(exchanges.takeOverlap(), isFalse);
  });

  test('takeRequestOverlaps_OnlyRequestsOfTheSameDevice_Overlap', () async {
    open('device a');
    open('device b').complete();
    await exchanges.untilNoneOf('device b');
    open('device b');
    open('device a');

    expect(exchanges.takeRequestOverlaps(), [
      RequestOverlap.separate,
      RequestOverlap.separate,
      RequestOverlap.separate,
      RequestOverlap.overlapping,
    ]);
    expect(exchanges.takeRequestOverlaps(), isEmpty);
  });
}
