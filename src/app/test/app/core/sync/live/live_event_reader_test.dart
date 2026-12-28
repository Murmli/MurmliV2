import 'dart:async';
import 'dart:convert';

import 'package:app/app/core/sync/live/live_event.dart';
import 'package:app/app/core/sync/live/live_event_reader.dart';
import 'package:flutter_test/flutter_test.dart';

const _connectedFrame = 'event: connected\ndata:\n\n';
const _changedFrame = 'event: changed\ndata:\n\n';
const _heartbeatFrame = ': heartbeat\n\n';
const _closingFrame = 'event: closing\ndata: {"reconnectWindowSeconds":60}\n\n';
const _unknownFrame = 'event: gr\u00fc\u00dfe \u{1F44B}\ndata: x\n\n';

const _allFrames =
    '$_connectedFrame$_heartbeatFrame$_unknownFrame$_changedFrame'
    '$_closingFrame';
const _allEvents = [
  LiveConnected(),
  LiveSignOfLife(),
  LiveSignOfLife(),
  LiveChanged(),
  LiveClosing(reconnectWindow: Duration(seconds: 60)),
];

Future<List<LiveEvent>> _read(List<List<int>> chunks) =>
    readLiveEvents(Stream.fromIterable(chunks)).toList();

void main() {
  test('readLiveEvents gives the event of each frame in one chunk', () async {
    expect(await _read([utf8.encode(_allFrames)]), _allEvents);
  });

  test('readLiveEvents gives the same events for frames split byte by byte, '
      'also inside a character', () async {
    expect(
      await _read([
        for (final byte in utf8.encode(_allFrames)) [byte],
      ]),
      _allEvents,
    );
  });

  test('readLiveEvents reads lines ending with a carriage return and a line '
      'feed, whole and split between the two', () async {
    final bytes = utf8.encode(_allFrames.replaceAll('\n', '\r\n'));

    expect(await _read([bytes]), _allEvents);
    expect(
      await _read([
        for (final byte in bytes) [byte],
      ]),
      _allEvents,
    );
  });

  test('readLiveEvents gives a sign of life for an unknown line and still '
      'reads the event around it', () async {
    expect(
      await _read([utf8.encode('event: changed\nretry: 5\ndata:\n\n')]),
      const [LiveSignOfLife(), LiveChanged()],
    );
  });

  test('readLiveEvents survives bytes that are no UTF-8', () async {
    expect(
      await _read([
        [0xff, 0xc3, 0x0a, 0x0a],
        utf8.encode(_changedFrame),
      ]),
      const [LiveSignOfLife(), LiveChanged()],
    );
  });

  test('readLiveEvents drops a frame cut off by the end', () async {
    expect(await _read([utf8.encode('event: changed\ndata:\n')]), isEmpty);
  });

  group('readLiveEvents gives closing without a window for', () {
    const unreadableFrames = {
      'broken JSON': 'event: closing\ndata: {"reconnectWindowSeconds":\n\n',
      'JSON that is no object': 'event: closing\ndata: 5\n\n',
      'a negative window':
          'event: closing\ndata: {"reconnectWindowSeconds":-1}\n\n',
      'a window that is no integer':
          'event: closing\ndata: {"reconnectWindowSeconds":1.5}\n\n',
      'a missing window': 'event: closing\ndata: {}\n\n',
      'missing data': 'event: closing\n\n',
    };

    for (final MapEntry(key: name, value: frame) in unreadableFrames.entries) {
      test(name, () async {
        expect(await _read([utf8.encode(frame)]), const [
          LiveClosing(reconnectWindow: null),
        ]);
      });
    }
  });

  test('readLiveEvents passes an error of the source on after the events '
      'before it', () async {
    final error = StateError('connection lost');
    final source = StreamController<List<int>>()
      ..add(utf8.encode(_connectedFrame))
      ..addError(error);
    unawaited(source.close());

    await expectLater(
      readLiveEvents(source.stream),
      emitsInOrder([const LiveConnected(), emitsError(same(error)), emitsDone]),
    );
  });

  test('cancelling the events cancels the source while it is silent', () async {
    var cancelled = false;
    final source = StreamController<List<int>>(
      onCancel: () => cancelled = true,
    );
    addTearDown(source.close);
    final subscription = readLiveEvents(source.stream).listen((_) {});
    await pumpEventQueue();

    await subscription.cancel();

    expect(cancelled, isTrue);
  });
}
