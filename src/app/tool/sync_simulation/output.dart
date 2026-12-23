import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

const _tailLength = 20;

final _token = RegExp(
  r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'
  r'|simulation-session-[A-Za-z0-9]+',
);

String maskTokens(String text) => text.replaceAll(_token, '<token>');

/// One line of the JSON reporter of `flutter test`, or a line of plain text.
class TestEvent {
  const TestEvent._(this.text, {this.error});

  factory TestEvent.parse(String line) {
    Object? json;
    try {
      json = jsonDecode(line);
    } on FormatException {
      json = null;
    }
    return switch (json) {
      {
        'type': 'error',
        'error': final String error,
        'stackTrace': final String stackTrace,
      } =>
        TestEvent._('$error\n$stackTrace', error: error),
      {'type': 'print', 'message': final String message} => TestEvent._(
        message,
      ),
      {'type': 'testStart', 'test': {'name': final String name}} => TestEvent._(
        'Test: $name',
      ),
      {'type': 'testDone', 'result': final String result} => TestEvent._(
        'Result: $result',
      ),
      {'type': 'done', 'success': final bool success} => TestEvent._(
        'Done: success=$success',
      ),
      _ => TestEvent._(line),
    };
  }

  final String text;
  final String? error;
}

/// The errors of a run, or the end of its output when it reported none.
String failureText({required List<TestEvent> events}) {
  final errors = [for (final event in events) ?event.error];
  if (errors.isNotEmpty) {
    return maskTokens(errors.join('\n'));
  }
  final lines = [
    for (final event in events) ...const LineSplitter().convert(event.text),
  ];
  return maskTokens(
    lines
        .skip(lines.length > _tailLength ? lines.length - _tailLength : 0)
        .join('\n'),
  );
}

/// The only writer of child output to a file, so no token reaches the disk.
class RunLog {
  RunLog(this.path)
    : _file = (File(
        path,
      )..parent.createSync(recursive: true)).openSync(mode: FileMode.write);

  final String path;
  final RandomAccessFile _file;
  final _tail = ListQueue<String>();
  var _closed = false;

  List<String> get tail => [..._tail];

  /// Ignores lines after [close], which a surviving child can still send.
  void add(String line) {
    if (_closed) {
      return;
    }
    for (final part in const LineSplitter().convert('${maskTokens(line)}\n')) {
      _file.writeStringSync('$part\n');
      _tail.add(part);
      if (_tail.length > _tailLength) {
        _tail.removeFirst();
      }
    }
  }

  void close() {
    _closed = true;
    _file.closeSync();
  }
}

/// The line of a section that takes a while. A terminal shows the elapsed
/// seconds behind it until [end] is called. A [transient] line exists only in a
/// terminal and is gone after [end], so that the result can take its place.
class ProgressLine {
  ProgressLine(this._text, {this.transient = false}) : _width = _text.length {
    if (!stdout.hasTerminal) {
      if (!transient) {
        stdout.writeln(_text);
      }
      return;
    }
    _shown = this;
    stdout.write(_text);
    final elapsed = Stopwatch()..start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final counted = '$_text (${elapsed.elapsed.inSeconds} s)';
      _width = counted.length;
      stdout.write('\r$counted');
    });
  }

  static ProgressLine? _shown;

  /// Ends the line that counts in the terminal, so that a message can follow.
  static void endShown() => _shown?.end();

  final String _text;
  final bool transient;
  Timer? _timer;
  int _width;

  void end() {
    if (_timer case final timer?) {
      timer.cancel();
      _timer = null;
      stdout.write(
        transient ? '\r${' ' * _width}\r' : '\r${_text.padRight(_width)}\n',
      );
    }
  }
}
