import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import 'seen_records.dart';

void main() {
  late ExchangeRecorder recorder;
  late SeenRecords seen;

  setUp(() {
    recorder = ExchangeRecorder();
    seen = SeenRecords(recorder.book);
  });

  int count(Set<String> ids, {String deviceName = 'device a'}) =>
      seen.countWith(deviceName, ids);

  test('countWith_BeforeTheSnapshot_CountsOnlyCurrentRecords', () {
    count({'first', 'second'});

    expect(count({'second'}), 1);
  });

  test('countWith_DeletedSinceTheSnapshot_CountsUntilTheNextAnswer', () {
    seen.noteServerSnapshot();
    count({'first', 'second'});
    recorder.record();
    expect(count({'second', 'third'}), 3);

    seen.noteServerRestore();
    recorder
      ..record(isReceived: false)
      ..record(statusCode: 503)
      ..record(deviceName: 'device b');
    expect(count({'third'}), 3);

    recorder.record();
    expect(count({'third'}), 1);
  });

  test('countWith_RecordsOfAForgottenAccount_DoNotCount', () {
    seen.noteServerSnapshot();
    count({'first'});
    count({'second'}, deviceName: 'device b');
    seen.forget('device a');

    expect(count({'third'}), 1);
    expect(count({'third'}, deviceName: 'device b'), 2);
  });

  test('countWith_RecordsOfAnotherDevice_DoNotCount', () {
    seen.noteServerSnapshot();
    count({'first'}, deviceName: 'device b');

    expect(count({'second'}), 1);
  });
}
