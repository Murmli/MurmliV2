import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/arguments.dart';
import '../../../tool/sync_simulation/output.dart';

void main() {
  const jsonWebToken = 'eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJhIn0.c2lnbmF0dXJl';
  const sessionToken = 'simulation-session-0a1b2c3d';

  String errorLine(String error, {int? testId}) => jsonEncode({
    'type': 'error',
    'testID': ?testId,
    'error': error,
    'stackTrace': 'convergence.dart 1:1',
    'isFailure': true,
  });

  String startLine(int testId, String name) => jsonEncode({
    'type': 'testStart',
    'test': {'id': testId, 'name': name},
  });

  String doneLine(
    int testId, {
    String result = 'success',
    bool hidden = false,
    bool skipped = false,
  }) => jsonEncode({
    'type': 'testDone',
    'testID': testId,
    'result': result,
    'hidden': hidden,
    'skipped': skipped,
  });

  String endLine({required bool success}) =>
      jsonEncode({'type': 'done', 'success': success});

  SimulationReport reportOf(
    List<String> lines, {
    List<String> arguments = const ['--seeds', '17-18', '--mode', 'sequential'],
  }) {
    final report = SimulationReport(parseArguments(arguments));
    lines.map(TestEvent.parse).forEach(report.add);
    return report;
  }

  group('maskTokens', () {
    test('a JSON web token inside a longer line is replaced', () {
      expect(
        maskTokens('Authorization: Bearer $jsonWebToken, retrying'),
        'Authorization: Bearer <token>, retrying',
      );
    });

    test('a session token inside a longer line is replaced', () {
      expect(
        maskTokens('session $sessionToken expired'),
        'session <token> expired',
      );
    });

    test('tokens inside a JSON string are replaced', () {
      expect(
        maskTokens('{"token":"$jsonWebToken","session":"$sessionToken"}'),
        '{"token":"<token>","session":"<token>"}',
      );
    });

    test('an ordinary line stays unchanged', () {
      const line = 'GET /v1/users/me 200 in 12 ms, trace id 0af7651916cd43dd';

      expect(maskTokens(line), line);
    });
  });

  group('TestEvent.parse', () {
    test('an error event becomes its error text with stack trace', () {
      final event = TestEvent.parse(errorLine('Devices a and b differ:'));

      expect(event.text, 'Devices a and b differ:\nconvergence.dart 1:1');
      expect(event.error, 'Devices a and b differ:');
    });

    test('a print event becomes its message', () {
      final event = TestEvent.parse(
        jsonEncode({'type': 'print', 'message': 'device a: round done'}),
      );

      expect(event.text, 'device a: round done');
      expect(event.error, isNull);
    });

    test('a plain line stays as it is', () {
      final event = TestEvent.parse('lib/main.dart:1:1: Error: not found');

      expect(event.text, 'lib/main.dart:1:1: Error: not found');
      expect(event.error, isNull);
    });
  });

  group('provesPass', () {
    final loading = [
      startLine(1, 'loading random_simulation.dart'),
      doneLine(1, hidden: true),
    ];
    final fixedFlow = [startLine(2, 'two devices converge'), doneLine(2)];
    final firstSeed = [startLine(3, 'seed 1 (sequential)'), doneLine(3)];
    final secondSeed = [startLine(4, 'seed 2 (sequential)'), doneLine(4)];
    final succeeded = endLine(success: true);
    const onlySeeds = ['--seeds', '1-2', '--mode', 'sequential'];

    test('every selected seed passed and a successful end prove it', () {
      expect(
        reportOf([
          ...loading,
          ...firstSeed,
          ...secondSeed,
          succeeded,
        ], arguments: onlySeeds).provesPass,
        isTrue,
      );
    });

    test('the default selection also needs the fixed flow', () {
      final seeds = [
        for (var seed = 1; seed <= 5; seed++)
          for (final (index, mode) in SimulationMode.values.indexed) ...[
            startLine(seed * 10 + index, 'seed $seed (${mode.name})'),
            doneLine(seed * 10 + index),
          ],
      ];

      expect(
        reportOf([
          ...loading,
          ...fixedFlow,
          ...seeds,
          succeeded,
        ], arguments: []).provesPass,
        isTrue,
      );
      expect(
        reportOf([...loading, ...seeds, succeeded], arguments: []).provesPass,
        isFalse,
      );
    });

    for (final (description, lines) in [
      ('a run that only loaded its file', [...loading, succeeded]),
      ('a seed that never ran', [...loading, ...firstSeed, succeeded]),
      (
        'a seed that ran in another mode',
        [
          ...firstSeed,
          startLine(4, 'seed 2 (concurrent)'),
          doneLine(4),
          succeeded,
        ],
      ),
      (
        'a passed test that is no seed',
        [...loading, ...firstSeed, ...fixedFlow, succeeded],
      ),
      (
        'a skipped seed',
        [
          ...firstSeed,
          startLine(4, 'seed 2 (sequential)'),
          doneLine(4, skipped: true),
          succeeded,
        ],
      ),
      (
        'a seed with an error after its end',
        [...firstSeed, ...secondSeed, errorLine('late', testId: 4), succeeded],
      ),
      ('passed seeds without an end', [...firstSeed, ...secondSeed]),
      (
        'passed seeds with a failed end',
        [...firstSeed, ...secondSeed, endLine(success: false)],
      ),
    ]) {
      test('$description proves nothing', () {
        expect(reportOf(lines, arguments: onlySeeds).provesPass, isFalse);
      });
    }
  });

  test(
    'finishedSeedRuns counts ended seed runs, passed or not, and no others',
    () {
      final report = reportOf([
        startLine(1, 'loading random_simulation.dart'),
        doneLine(1, hidden: true),
        startLine(2, 'two devices converge'),
        doneLine(2),
        startLine(3, 'seed 1 (sequential)'),
        doneLine(3, result: 'failure'),
        startLine(4, 'seed 1 (concurrent)'),
        doneLine(4),
        startLine(5, 'seed 2 (sequential)'),
      ], arguments: []);

      expect(report.finishedSeedRuns, 2);
      expect(report.seedRunCount, 15);
    },
  );

  test(
    'failedSeedRuns counts ended seed runs without a pass and no others',
    () {
      final report = reportOf([
        startLine(2, 'two devices converge'),
        doneLine(2, result: 'failure'),
        startLine(3, 'seed 1 (sequential)'),
        doneLine(3, result: 'failure'),
        startLine(4, 'seed 2 (sequential)'),
        doneLine(4),
        startLine(5, 'seed 3 (sequential)'),
        errorLine('Devices differ', testId: 5),
      ], arguments: []);

      expect(report.failedSeedRuns, 1);
    },
  );

  group('RunLog', () {
    test('after a failed write it keeps the tail and reports it once', () {
      final errors = _RecordingStdout(hasTerminal: false);
      final file = _FullDiskFile();
      IOOverrides.runZoned(
        () {
          RunLog('full/run.log')
            ..add('first')
            ..add('second $sessionToken')
            ..close();
        },
        createFile: (_) => file,
        stderr: () => errors,
      );

      expect(file.writeAttempts, 1);
      expect(
        errors.text.toString(),
        'The log full/run.log is incomplete: No space left\n',
      );
    });
  });

  group('ProgressLine', () {
    String written({required bool hasTerminal, required bool transient}) {
      final output = _RecordingStdout(hasTerminal: hasTerminal);
      IOOverrides.runZoned(
        () => ProgressLine('Environment: stopping', transient: transient).end(),
        stdout: () => output,
      );
      return output.text.toString();
    }

    test('without a terminal a lasting line is printed once', () {
      expect(
        written(hasTerminal: false, transient: false),
        'Environment: stopping\n',
      );
    });

    test('without a terminal a transient line prints nothing', () {
      expect(written(hasTerminal: false, transient: true), isEmpty);
    });

    test('in a terminal a transient line is blanked again', () {
      const line = 'Environment: stopping';

      expect(
        written(hasTerminal: true, transient: true),
        '$line\r${' ' * line.length}\r',
      );
    });
  });

  test('in a terminal a shorter new text blanks the rest of the old one', () {
    final output = _RecordingStdout(hasTerminal: true);
    IOOverrides.runZoned(() {
      final line = ProgressLine('Simulation: running')..text = 'Simulation: ok';
      line.end();
    }, stdout: () => output);

    expect(
      output.text.toString(),
      'Simulation: running\rSimulation: ok     \n',
    );
  });

  group('failureText', () {
    String repeatLine(int seed) =>
        'Repeat with: fvm dart run tool/sync_simulation.dart '
        '--seeds $seed --steps 100 --mode sequential';

    test('each failed seed has its masked errors and its repeat line', () {
      final report = reportOf([
        startLine(3, 'seed 17 (sequential)'),
        errorLine('Devices differ: $sessionToken', testId: 3),
        errorLine('second error', testId: 3),
        doneLine(3, result: 'failure'),
        startLine(4, 'seed 18 (sequential)'),
        errorLine('TimeoutException after 0:01:50', testId: 4),
        doneLine(4, result: 'error'),
      ]);

      expect(report.failureText().split('\n'), [
        'Devices differ: <token>',
        'second error',
        repeatLine(17),
        'TimeoutException after 0:01:50',
        repeatLine(18),
      ]);
    });

    test('a seed cut off by the end of the run has its repeat line', () {
      final report = reportOf([
        startLine(3, 'seed 17 (sequential)'),
        doneLine(3),
        startLine(4, 'seed 18 (sequential)'),
      ]);

      expect(report.failureText(reason: 'Too slow').split('\n'), [
        'Too slow',
        'seed 18 (sequential) did not pass.',
        repeatLine(18),
      ]);
    });

    for (final (failed, passed) in [
      ('concurrent', 'overlapping'),
      ('overlapping', 'concurrent'),
    ]) {
      test('a failed $failed seed is told apart from its passed runs and warns '
          'of another course', () {
        final report = reportOf(
          [
            startLine(3, 'seed 17 (sequential)'),
            doneLine(3),
            startLine(4, 'seed 17 ($passed)'),
            doneLine(4),
            startLine(5, 'seed 17 ($failed)'),
            errorLine('Devices differ', testId: 5),
            doneLine(5, result: 'failure'),
          ],
          arguments: ['--seeds', '17'],
        );

        expect(report.failureText().split('\n'), [
          'Devices differ',
          'Repeat with: fvm dart run tool/sync_simulation.dart '
              '--seeds 17 --steps 100 --mode $failed',
          contains('may take another course'),
        ]);
      });
    }

    test('seeds that never ran are named', () {
      expect(
        reportOf([endLine(success: true)]).failureText(reason: 'No proof'),
        'No proof\nDid not run: seed 17 (sequential), seed 18 (sequential)',
      );
    });

    test('a missing pass of the fixed flow is named', () {
      expect(
        reportOf(
          [errorLine('broken')],
          arguments: ['--steps', '1', '--mode', 'concurrent'],
        ).failureText(),
        'broken\n'
        'The fixed flow did not pass.\n'
        'Did not run: seed 1 (concurrent), seed 2 (concurrent), '
        'seed 3 (concurrent), seed 4 (concurrent), seed 5 (concurrent)',
      );
    });

    test('errors of no seed follow each other in order, masked', () {
      final report = reportOf([
        errorLine('first $sessionToken'),
        'a plain line',
        errorLine('second', testId: 1),
      ]);

      expect(
        report.failureText(),
        'first <token>\nsecond\nDid not run: seed 17 (sequential), seed 18 (sequential)',
      );
    });

    test('without an error event the last 20 lines are returned, masked', () {
      final report = reportOf([
        for (var number = 1; number <= 24; number++) 'line $number',
        'token $jsonWebToken',
      ]);

      expect(report.failureText().split('\n'), [
        for (var number = 6; number <= 24; number++) 'line $number',
        'token <token>',
        'Did not run: seed 17 (sequential), seed 18 (sequential)',
      ]);
    });
  });
}

class _FullDiskFile implements File, RandomAccessFile {
  var writeAttempts = 0;

  @override
  Directory get parent => Directory.systemTemp;

  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) => this;

  @override
  void writeStringSync(String string, {Encoding encoding = utf8}) {
    writeAttempts++;
    throw const FileSystemException('No space left');
  }

  @override
  void closeSync() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingStdout implements Stdout {
  _RecordingStdout({required this.hasTerminal});

  @override
  final bool hasTerminal;

  final text = StringBuffer();

  @override
  void write(Object? object) => text.write(object);

  @override
  void writeln([Object? object = '']) => text.write('$object\n');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
