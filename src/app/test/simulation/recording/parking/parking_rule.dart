import 'package:app/app/core/sync/protocol/sync_request.dart';

const failuresBeforeParking = 5;
const _failingPeriodBeforeParking = Duration(hours: 1);

/// A `failed` result that reached the app, with the clock of its device.
typedef DeliveredFailure = ({SyncRequestCommand command, DateTime deviceTime});

/// The documented rule, without code of the app.
class ParkingRule {
  final _failures = <String, ({int count, DateTime firstTime})>{};

  /// Counts the failure and returns whether the app has to park the command.
  bool parksAfter(DeliveredFailure failure) {
    final (:command, :deviceTime) = failure;
    final previous = _failures[command.id];
    final count = (previous?.count ?? 0) + 1;
    final firstTime = previous?.firstTime ?? deviceTime;
    if (count >= failuresBeforeParking &&
        deviceTime.difference(firstTime) >= _failingPeriodBeforeParking) {
      _failures.remove(command.id);
      return true;
    }
    _failures[command.id] = (count: count, firstTime: firstTime);
    return false;
  }
}
