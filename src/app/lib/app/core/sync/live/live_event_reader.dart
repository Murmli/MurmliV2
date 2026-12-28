import 'dart:async';
import 'dart:convert';

import 'live_event.dart';

/// Reads the Server-Sent Events of the live channel. No input makes it fail;
/// errors of [bytes] pass through, and a frame cut off by the end is dropped.
Stream<LiveEvent> readLiveEvents(Stream<List<int>> bytes) =>
    Stream.eventTransformed(
      const LineSplitter().bind(
        const Utf8Decoder(allowMalformed: true).bind(bytes),
      ),
      _LiveEventSink.new,
    );

class _LiveEventSink implements EventSink<String> {
  _LiveEventSink(this._events);

  final EventSink<LiveEvent> _events;
  String? _eventName;
  final _dataLines = <String>[];

  @override
  void add(String line) {
    if (line.isEmpty) {
      _completeFrame();
      return;
    }
    final (field, value) = _splitField(line);
    switch (field) {
      case 'event':
        _eventName = value;
      case 'data':
        _dataLines.add(value);
      default:
        _events.add(const LiveSignOfLife());
    }
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _events.addError(error, stackTrace);

  @override
  void close() => _events.close();

  void _completeFrame() {
    if (_eventName == null && _dataLines.isEmpty) {
      return;
    }
    _events.add(switch (_eventName) {
      'connected' => const LiveConnected(),
      'changed' => const LiveChanged(),
      'closing' => LiveClosing(
        reconnectWindow: _readReconnectWindow(_dataLines.join('\n')),
      ),
      _ => const LiveSignOfLife(),
    });
    _eventName = null;
    _dataLines.clear();
  }
}

(String, String) _splitField(String line) {
  final colon = line.indexOf(':');
  if (colon < 0) {
    return (line, '');
  }
  final value = line.substring(colon + 1);
  return (
    line.substring(0, colon),
    value.startsWith(' ') ? value.substring(1) : value,
  );
}

Duration? _readReconnectWindow(String data) {
  try {
    return switch (jsonDecode(data)) {
      {'reconnectWindowSeconds': final int seconds} when seconds >= 0 =>
        Duration(seconds: seconds),
      _ => null,
    };
  } on FormatException {
    return null;
  }
}
