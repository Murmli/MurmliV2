import 'dart:async';
import 'dart:io';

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

/// Completes with the first Ctrl+C.
final _interrupt = Completer<void>();

Future<void> main(List<String> arguments) async {
  final console = InterruptConsole.open();
  var passed = false;
  try {
    console.interrupts.listen(_onInterrupt);
    passed = await _run(arguments);
  } on Object catch (error, stackTrace) {
    stderr.writeln(maskTokens('$error\n$stackTrace'));
  } finally {
    await console.restore();
  }
  await stdout.flush();
  await stderr.flush();
  exit(
    _interrupt.isCompleted
        ? _interruptedExitCode
        : passed
        ? 0
        : 1,
  );
}

void _onInterrupt(void _) {
  ProgressLine.endShown();
  if (_interrupt.isCompleted) {
    stdout.writeln('Still stopping, please wait');
    return;
  }
  stdout.writeln('Interrupted: stopping the simulation and its environment');
  _interrupt.complete();
}

Future<bool> _run(List<String> arguments) async {
  if (arguments.isNotEmpty) {
    stderr.writeln('The command takes no arguments.');
    return false;
  }
  try {
    await readOutput('docker', ['version', '--format', '{{.Server.Version}}']);
  } on Exception {
    if (!_interrupt.isCompleted) {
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
  if (_interrupt.isCompleted) {
    _reportEnvironment(attached: attached != null, stopped: true);
    return false;
  }
  final runId = '${_timestamp()}-$pid';
  final simulationLog = _openLog('$runId-simulation.log');
  final environmentLog = attached == null
      ? _openLog('$runId-environment.log')
      : null;
  final logs = [?environmentLog, simulationLog];
  return _withLogs(logs, () async {
    if (!await stopLeftovers(Directory(_logPath('')), log: logs.first.add)) {
      _reportFailure('The run was not started.', logs);
      return false;
    }
    // Ending leftovers is never cut in half, so an interrupt takes effect here.
    if (_interrupt.isCompleted) {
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
      if (!_interrupt.isCompleted) {
        passed = await Future.any([
          _interrupt.future.then((_) => false),
          environmentLog == null
              ? _runInRunningEnvironment(run, attached!, simulationLog)
              : _runInNewEnvironment(run, environmentLog, simulationLog),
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
  SimulationUrls urls,
  RunLog simulationLog,
) {
  stdout.writeln('Environment: using the running one at ${urls.controlUrl}');
  return _runSimulation(run, urls, simulationLog: simulationLog);
}

Future<bool> _runInNewEnvironment(
  SimulationRun run,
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
    if (_interrupt.isCompleted) {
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
  if (_interrupt.isCompleted) {
    return false;
  }
  starting.end();
  stdout.writeln('Environment: ready');
  return _runSimulation(
    run,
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
  SimulationUrls urls, {
  required RunLog simulationLog,
  RunLog? environmentLog,
}) async {
  final running = ProgressLine('Simulation: running');
  final events = <TestEvent>[];
  final flutterDirectory = File(Platform.resolvedExecutable)
      .parent
      .parent
      .parent
      .parent
      .uri;
  final int code;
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
        'test/simulation/convergence_simulation.dart',
      ],
      workingDirectory: Directory.current.path,
      environment: {
        apiUrlsVariable: urls.apiUrls.join(','),
        controlUrlVariable: '${urls.controlUrl}',
      },
      onLine: (line) {
        final event = TestEvent.parse(line);
        events.add(event);
        simulationLog.add(event.text);
      },
    );
    code = await simulation.exitCode;
    await simulation.drain();
  } finally {
    running.end();
  }
  if (_interrupt.isCompleted) {
    return false;
  }
  if (code == 0) {
    stdout.writeln('Simulation: passed');
    return true;
  }
  stdout.writeln('Simulation: failed');
  _reportFailure(failureText(events: events), [?environmentLog, simulationLog]);
  return false;
}
