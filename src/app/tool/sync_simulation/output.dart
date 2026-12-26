import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'arguments.dart';

const _tailLength = 20;

final _token = RegExp(
  r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*'
  r'|simulation-session-[A-Za-z0-9]+',
);

String maskTokens(String text) => text.replaceAll(_token, '<token>');

/// One line of the JSON reporter of `flutter test`, or a line of plain text.
class TestEvent {
  const TestEvent._(
    this.text, {
    this.testId,
    this.testName,
    this.error,
    this.isTestEnd = false,
    this.isPassedTest = false,
    this.isSuccessfulEnd = false,
  });

  factory TestEvent.parse(String line) {
    Object? json;
    try {
      json = jsonDecode(line);
    } on FormatException {
      json = null;
    }
    final testId = switch (json) {
      {'testID': final int id} || {'test': {'id': final int id}} => id,
      _ => null,
    };
    return switch (json) {
      {
        'type': 'error',
        'error': final String error,
        'stackTrace': final String stackTrace,
      } =>
        TestEvent._('$error\n$stackTrace', testId: testId, error: error),
      {'type': 'print', 'message': final String message} => TestEvent._(
        message,
      ),
      {'type': 'testStart', 'test': {'name': final String name}} => TestEvent._(
        'Test: $name',
        testId: testId,
        testName: name,
      ),
      {
        'type': 'testDone',
        'result': final String result,
        'hidden': final bool hidden,
        'skipped': final bool skipped,
      } =>
        TestEvent._(
          skipped ? 'Result: skipped' : 'Result: $result',
          testId: testId,
          isTestEnd: true,
          // Loading a test file counts as a hidden test.
          isPassedTest: result == 'success' && !hidden && !skipped,
        ),
      {'type': 'done', 'success': final bool success} => TestEvent._(
        'Done: success=$success',
        isSuccessfulEnd: success,
      ),
      _ => TestEvent._(line),
    };
  }

  final String text;
  final int? testId;
  final String? testName;
  final String? error;
  final bool isTestEnd;
  final bool isPassedTest;
  final bool isSuccessfulEnd;
}

/// What `flutter test` reported about the tests of [selection].
class SimulationReport {
  SimulationReport(this.selection);

  final SimulationSelection selection;
  final _outputTail = ListQueue<String>();

  /// In the order they appeared. The key null collects errors of no test.
  final _tests = <int?, _ReportedTest>{};
  var _endedSuccessfully = false;

  late final _seedRuns = seedRunsOf(selection.seeds, selection.modes);

  int get seedRunCount => _seedRuns.length;

  int get finishedSeedRuns =>
      _seedTests.values.where((test) => test.hasEnded).length;

  int get failedSeedRuns => _seedTests.values
      .where((test) => test.hasEnded && !test.hasPassed)
      .length;

  /// Whether every selected test ran and passed. The exit code 0 of `flutter
  /// test` also covers a run that skipped every test.
  bool get provesPass {
    final seedTests = _seedTests;
    return _endedSuccessfully &&
        _fixedFlowSatisfied &&
        _seedRuns.every((run) => seedTests[run]?.hasPassed ?? false);
  }

  Map<SeedRun, _ReportedTest> get _seedTests {
    final testsByName = {for (final test in _tests.values) ?test.name: test};
    return {for (final run in _seedRuns) run: ?testsByName[seedTestName(run)]};
  }

  bool get _fixedFlowSatisfied {
    final seedTests = _seedTests.values.toSet();
    return !selection.includesFixedFlow ||
        _tests.values.any(
          (test) => test.hasPassed && !seedTests.contains(test),
        );
  }

  void add(TestEvent event) {
    for (final line in const LineSplitter().convert(event.text)) {
      _outputTail.add(line);
      if (_outputTail.length > _tailLength) {
        _outputTail.removeFirst();
      }
    }
    _endedSuccessfully |= event.isSuccessfulEnd;
    if (event.testId == null && event.error == null) {
      return;
    }
    final test = _tests.putIfAbsent(event.testId, _ReportedTest.new);
    test.name ??= event.testName;
    test.hasEnded |= event.isTestEnd;
    test.endedAsPassed |= event.isPassedTest;
    if (event.error case final error?) {
      test.errors.add(error);
    }
  }

  /// The errors of the run, each failed seed with the command that repeats it,
  /// and the selected tests that are missing. It starts with [reason], or
  /// without one and without any error with the end of the output.
  String failureText({String? reason}) {
    final seedTests = _seedTests;
    final runs = {
      for (final MapEntry(key: run, value: test) in seedTests.entries)
        test: run,
    };
    final missing = [
      for (final run in _seedRuns)
        if (!seedTests.containsKey(run)) seedTestName(run),
    ];
    return maskTokens(
      [
        if (reason != null)
          reason
        else if (_tests.values.every((test) => test.errors.isEmpty))
          ..._outputTail,
        for (final test in _tests.values) ...[
          ...test.errors,
          if (runs[test] case final run? when !test.hasPassed) ...[
            if (test.errors.isEmpty) '${test.name} did not pass.',
            'Repeat with: ${repeatCommand(run, steps: selection.steps)}',
            if (run.mode != SimulationMode.sequential)
              'The devices act at the same time, so the repetition may take '
                  'another course.',
          ],
        ],
        if (!_fixedFlowSatisfied) 'The fixed flow did not pass.',
        if (missing.isNotEmpty) 'Did not run: ${missing.join(', ')}',
      ].join('\n'),
    );
  }
}

class _ReportedTest {
  String? name;
  final errors = <String>[];
  var hasEnded = false;
  var endedAsPassed = false;

  /// An error can still follow the end of a passed test.
  bool get hasPassed => endedAsPassed && errors.isEmpty;
}

/// The only writer of child output to a file, so no token reaches the disk.
/// It never throws: after a failed write only the [tail] is kept.
class RunLog {
  RunLog(this.path)
    : _file = (File(
        path,
      )..parent.createSync(recursive: true)).openSync(mode: FileMode.write);

  final String path;
  final RandomAccessFile _file;
  final _tail = ListQueue<String>();
  var _closed = false;
  var _incomplete = false;

  List<String> get tail => [..._tail];

  /// Ignores lines after [close], which a surviving child can still send.
  void add(String line) {
    if (_closed) {
      return;
    }
    for (final part in const LineSplitter().convert('${maskTokens(line)}\n')) {
      if (!_incomplete) {
        _writing(() => _file.writeStringSync('$part\n'));
      }
      _tail.add(part);
      if (_tail.length > _tailLength) {
        _tail.removeFirst();
      }
    }
  }

  void close() {
    _closed = true;
    _writing(_file.closeSync);
  }

  void _writing(void Function() action) {
    try {
      action();
    } on FileSystemException catch (error) {
      if (!_incomplete) {
        _incomplete = true;
        stderr.writeln('The log $path is incomplete: ${error.message}');
      }
    }
  }
}

/// The line of a section that takes a while. A terminal shows the elapsed
/// seconds behind it until [end] is called. A [transient] line exists only in a
/// terminal and is gone after [end], so that the result can take its place.
class ProgressLine {
  ProgressLine(this.text, {this.transient = false}) : _width = text.length {
    if (!stdout.hasTerminal) {
      if (!transient) {
        stdout.writeln(text);
      }
      return;
    }
    _shown = this;
    stdout.write(text);
    final elapsed = Stopwatch()..start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final counted = '$text (${elapsed.elapsed.inSeconds} s)';
      stdout.write('\r${counted.padRight(_width)}');
      _width = counted.length;
    });
  }

  static ProgressLine? _shown;

  /// Ends the line that counts in the terminal, so that a message can follow.
  static void endShown() => _shown?.end();

  /// A new text shows up in the terminal with the next second or [end].
  String text;
  final bool transient;
  Timer? _timer;
  int _width;

  void end() {
    if (_timer case final timer?) {
      timer.cancel();
      _timer = null;
      stdout.write(
        transient ? '\r${' ' * _width}\r' : '\r${text.padRight(_width)}\n',
      );
    }
  }
}
