import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import 'parking_rule.dart';

const _hour = Duration(hours: 1);
const _instant = Duration(milliseconds: 1);

void main() {
  final command = SyncRequestCommandMapper.fromMap(
    listCommand('rename', kind: 'setFields'),
  );

  /// What the rule demands after failures at these times since the start.
  List<bool> parkingsAfter(List<Duration> times) {
    final rule = ParkingRule();
    return [
      for (final time in times)
        rule.parksAfter((
          command: command,
          deviceTime: DateTime.utc(2026).add(time),
        )),
    ];
  }

  test('parksAfter_FifthFailureWithinTheHour_WaitsForTheNextAfterIt', () {
    expect(
      parkingsAfter([
        Duration.zero,
        Duration.zero,
        Duration.zero,
        Duration.zero,
        _hour - _instant,
        _hour,
      ]),
      [false, false, false, false, false, true],
    );
  });

  test('parksAfter_FifthFailureExactlyAnHourAfterTheFirst_Parks', () {
    expect(
      parkingsAfter([
        Duration.zero,
        _instant,
        _instant,
        _hour - _instant,
        _hour,
      ]),
      [false, false, false, false, true],
    );
  });

  test('parksAfter_FourthFailureAfterTheHour_Stays', () {
    expect(parkingsAfter([Duration.zero, _hour, _hour, _hour * 2]), [
      false,
      false,
      false,
      false,
    ]);
  });

  test('parksAfter_ClockSetBack_Stays', () {
    expect(
      parkingsAfter([Duration.zero, _instant, _instant, _instant, -_hour * 5]),
      [false, false, false, false, false],
    );
  });
}
