import 'dart:async';
import 'dart:io';

import 'sync_simulation/arguments.dart';
import 'sync_simulation/console.dart';
import 'sync_simulation/environment.dart';
import 'sync_simulation/output.dart';
import 'sync_simulation/processes.dart';
import 'sync_simulation/run_state.dart';
import 'sync_simulation/simulation_run.dart';

const _backendDirectory = '../backend';
const _testProject = 'Murmli.Backend.Api.Tests';
const _logDirectory = 'build/sync_simulation';
const _interruptedExitCode = 130;
// The fixed flow gives up after 5 minutes and each run of a seed after its
// `seedLimit`, which comes on top, but they start only once `flutter test` got
// its lock and compiled, which have no limit.
const _simulationBaseLimit = Duration(minutes: 10);
// The flush of a closed output never completes.
const _flushLimit = Duration(seconds: 5);

/// Completes with the first Ctrl+C or uncaught error, which both end the run.
final _abort = Completer<void>();
var _interrupted = false;
var _hasUncaughtError = false;
RunLog? _errorLog;

void main(List<String> arguments) {
  // An uncaught error would end the program without stopping the run.
  runZonedGuarded(() => unawaited(_runToExit(arguments)), _onUncaughtError);
}

Future<void> _runToExit(List<String> arguments) async {
  InterruptConsole? console;
  var passed = false;
  try {
    console = InterruptConsole.open();
    console.interrupts.listen(_onInterrupt);
    passed = await _run(arguments);
  } on Object catch (error, stackTrace) {
    _onUncaughtError(error, stackTrace);
  } finally {
    await console?.restore().catchError(_onUncaughtError);
  }
  await _flush(stdout);
  await _flush(stderr);
  exit(
    _interrupted
        ? _interruptedExitCode
        : passed && !_hasUncaughtError
        ? 0
        : 1,
  );
}

void _onInterrupt(void _) {
  ProgressLine.endShown();
  if (_abort.isCompleted) {
    stdout.writeln('Still stopping, please wait');
    return;
  }
  stdout.writeln('Interrupted: stopping the simulation and its environment');
  _interrupted = true;
  _abort.complete();
}

/// Only the first one is reported, because writing to a closed output raises
/// further ones.
void _onUncaughtError(Object error, StackTrace stackTrace) {
  if (_hasUncaughtError) {
    return;
  }
  _hasUncaughtError = true;
  // Also for an end that does not reach `exit`.
  exitCode = 1;
  final text = maskTokens('$error\n$stackTrace');
  _errorLog?.add(text);
  ProgressLine.endShown();
  try {
    stderr.writeln(text);
  } on StateError {
    // A closed output takes nothing while its flush is pending.
  }
  if (!_abort.isCompleted) {
    _abort.complete();
  }
}

Future<void> _flush(IOSink output) async {
  try {
    await output.flush().timeout(_flushLimit);
  } on Object catch (error, stackTrace) {
    _onUncaughtError(error, stackTrace);
  }
}

Future<bool> _run(List<String> arguments) async {
  final SimulationSelection selection;
  try {
    selection = parseArguments(arguments);
  } on FormatException catch (error) {
    stderr
      ..writeln(maskTokens(error.message))
      ..writeln(simulationUsage);
    return false;
  }
  try {
    await readOutput('docker', ['version', '--format', '{{.Server.Version}}']);
  } on Exception {
    if (!_abort.isCompleted) {
      stderr.writeln(
        'Docker is not reachable. '
        'Start Docker Desktop and run the command again.',
      );
      return false;
    }
  }
  final SimulationUrls? attached;
  try {
    attached = readAttachedUrls(Platform.environment);
  } on FormatException catch (error) {
    stderr.writeln(maskTokens(error.message));
    return false;
  }
  if (_abort.isCompleted) {
    _reportEnvironment(attached: attached != null, stopped: true);
    return false;
  }
  final runId = '${_timestamp()}-$pid';
  final simulationLog = _openLog('$runId-simulation.log');
  final environmentLog = attached == null
      ? _openLog('$runId-environment.log')
      : null;
  final logs = [?environmentLog, simulationLog];
  _errorLog = logs.first;
  return _withLogs(logs, () async {
    if (!await stopLeftovers(Directory(_logPath('')), log: logs.first.add)) {
      _reportFailure('The run was not started.', logs);
      return false;
    }
    // Ending leftovers is never cut in half, so an abort takes effect here.
    if (_abort.isCompleted) {
      _reportEnvironment(attached: attached != null, stopped: true);
      return false;
    }
    final run = await SimulationRun.begin(
      RunStateFile(_logPath('$runId.json')),
      log: logs.first.add,
    );
    var passed = false;
    var stopped = false;
    try {
      if (!_abort.isCompleted) {
        passed = await Future.any([
          _abort.future.then((_) => false),
          environmentLog == null
              ? _runInRunningEnvironment(
                  run,
                  selection,
                  attached!,
                  simulationLog,
                )
              : _runInNewEnvironment(
                  run,
                  selection,
                  environmentLog,
                  simulationLog,
                ),
        ]);
      }
    } finally {
      stopped = await run.stop();
      if (!stopped) {
        for (final log in logs) {
          stderr.writeln('Log: ${log.path}');
        }
      }
      _reportEnvironment(attached: environmentLog == null, stopped: stopped);
    }
    return passed && stopped;
  });
}

Future<bool> _withLogs(List<RunLog> logs, Future<bool> Function() run) async {
  try {
    return await run();
  } on Object catch (error, stackTrace) {
    logs.first.add('$error\n$stackTrace');
    _reportFailure('$error', logs);
    return false;
  } finally {
    for (final log in logs) {
      log.close();
    }
  }
}

String _timestamp() {
  final now = DateTime.now();
  String digits(int value) => '$value'.padLeft(2, '0');
  return '${now.year}${digits(now.month)}${digits(now.day)}-'
      '${digits(now.hour)}${digits(now.minute)}${digits(now.second)}';
}

String _logPath(String fileName) =>
    Directory.current.uri.resolve('$_logDirectory/$fileName').toFilePath();

RunLog _openLog(String fileName) => RunLog(_logPath(fileName));

void _reportFailure(String text, List<RunLog> logs) {
  stderr.writeln(maskTokens(text));
  for (final log in logs) {
    stderr.writeln('Log: ${log.path}');
  }
}

void _reportEnvironment({required bool attached, required bool stopped}) {
  if (attached) {
    stdout.writeln('Environment: left running');
  } else if (stopped) {
    stdout.writeln('Environment: stopped');
  }
}

Future<bool> _runInRunningEnvironment(
  SimulationRun run,
  SimulationSelection selection,
  SimulationUrls urls,
  RunLog simulationLog,
) {
  stdout.writeln('Environment: using the running one at ${urls.controlUrl}');
  return _runSimulation(run, selection, urls, simulationLog: simulationLog);
}

Future<bool> _runInNewEnvironment(
  SimulationRun run,
  SimulationSelection selection,
  RunLog environmentLog,
  RunLog simulationLog,
) async {
  final starting = ProgressLine('Environment: starting');
  final startTime = Stopwatch()..start();
  final SimulationUrls urls;
  try {
    await _build(run, environmentLog);
    final lines = StreamController<String>();
    final dotnetTest = await run.start(
      ProcessRole.environment,
      'dotnet',
      [
        'test',
        '--no-build',
        '--project',
        _testProject,
        '--explicit',
        'only',
        '--filter-method',
        '*ServeEnvironment_UntilCancelled_KeepsRunning',
      ],
      workingDirectory: _backendDirectory,
      onLine: (line) {
        environmentLog.add(line);
        lines.add(line);
      },
    );
    urls = await waitForUrls(
      lines.stream,
      exitCode: dotnetTest.exitCode,
      deadline: environmentStartDeadline - startTime.elapsed,
    );
    await run.requireEnvironmentIdentified();
  } on Object catch (error, stackTrace) {
    // Stopping the run is what ended the start.
    if (_abort.isCompleted) {
      return false;
    }
    starting.end();
    stdout.writeln('Environment: failed to start');
    _reportFailure(['$error', ...environmentLog.tail].join('\n'), [
      environmentLog,
    ]);
    environmentLog.add('$error\n$stackTrace');
    return false;
  }
  if (_abort.isCompleted) {
    return false;
  }
  starting.end();
  stdout.writeln('Environment: ready');
  return _runSimulation(
    run,
    selection,
    urls,
    environmentLog: environmentLog,
    simulationLog: simulationLog,
  );
}

Future<void> _build(SimulationRun run, RunLog log) async {
  final build = await run.start(
    ProcessRole.build,
    'dotnet',
    // Build servers would outlive the command.
    ['build', _testProject, '--disable-build-servers'],
    workingDirectory: _backendDirectory,
    onLine: log.add,
  );
  final code = await build.exitCode.timeout(
    environmentStartDeadline,
    onTimeout: () => throw environmentStartDeadlinePassed,
  );
  await build.drain();
  if (code != 0) {
    throw const EnvironmentStartException(
      'The build of the environment failed.',
    );
  }
}

Future<bool> _runSimulation(
  SimulationRun run,
  SimulationSelection selection,
  SimulationUrls urls, {
  required RunLog simulationLog,
  RunLog? environmentLog,
}) async {
  final running = ProgressLine('Simulation: running');
  final duration = Stopwatch()..start();
  final report = SimulationReport(selection);
  void showProgress() => running.text =
      'Simulation: running, ${report.finishedSeedRuns} '
      'of ${report.seedRunCount} seed runs done, '
      '${report.failedSeedRuns} failed';
  showProgress();
  final limit =
      _simulationBaseLimit + seedLimit(selection.steps) * report.seedRunCount;
  final flutterDirectory = File(Platform.resolvedExecutable)
      .parent
      .parent
      .parent
      .parent
      .uri;
  final int? code;
  try {
    final simulation = await run.start(
      ProcessRole.flutter,
      flutterDirectory
          .resolve(Platform.isWindows ? 'flutter.bat' : 'flutter')
          .toFilePath(),
      [
        'test',
        '--no-pub',
        '--reporter',
        'json',
        // All files share one server and its clock.
        '--concurrency=1',
        if (selection.includesFixedFlow)
          'test/simulation/convergence_simulation.dart',
        'test/simulation/random_simulation.dart',
      ],
      workingDirectory: Directory.current.path,
      environment: {
        apiUrlsVariable: urls.apiUrls.join(','),
        controlUrlVariable: '${urls.controlUrl}',
        seedsVariable: '${selection.seeds}',
        stepsVariable: '${selection.steps}',
        modesVariable: selection.modes.map((mode) => mode.name).join(','),
      },
      onLine: (line) {
        final event = TestEvent.parse(line);
        report.add(event);
        simulationLog.add(event.text);
        if (event.isTestEnd) {
          showProgress();
        }
      },
    );
    code = await simulation.exitCode
        .then<int?>((code) => code)
        .timeout(limit, onTimeout: () => null);
    if (code != null) {
      await simulation.drain();
    }
  } finally {
    running.end();
  }
  if (_abort.isCompleted) {
    return false;
  }
  final failure = switch (code) {
    null => report.failureText(
      reason: 'flutter test did not end within ${limit.inSeconds} s.',
    ),
    0 when report.provesPass => null,
    0 => report.failureText(
      reason: 'flutter test ended without proving that every test passed.',
    ),
    _ => report.failureText(),
  };
  final seconds = duration.elapsed.inSeconds;
  if (failure == null) {
    stdout.writeln('Simulation: passed ($seconds s)');
    return true;
  }
  stdout.writeln('Simulation: failed ($seconds s)');
  _reportFailure(failure, [?environmentLog, simulationLog]);
  return false;
}
