import 'dart:async';
import 'dart:io';

import 'sync_simulation/environment.dart';
import 'sync_simulation/output.dart';
import 'sync_simulation/processes.dart';

const environmentStartDeadline = Duration(minutes: 5);
const _stopDeadline = Duration(seconds: 90);
const _backendDirectory = '../backend';
const _testProject = 'Murmli.Backend.Api.Tests';
const _logDirectory = 'build/sync_simulation';

Future<void> main(List<String> arguments) async {
  final passed = await _run(arguments);
  await stdout.flush();
  await stderr.flush();
  exit(passed ? 0 : 1);
}

Future<bool> _run(List<String> arguments) async {
  if (arguments.isNotEmpty) {
    stderr.writeln('The command takes no arguments.');
    return false;
  }
  try {
    await readOutput('docker', ['version', '--format', '{{.Server.Version}}']);
  } on Exception {
    stderr.writeln(
      'Docker is not reachable. Start Docker Desktop and run the command again.',
    );
    return false;
  }
  final SimulationUrls? attached;
  try {
    attached = readAttachedUrls(Platform.environment);
  } on FormatException catch (error) {
    stderr.writeln(maskTokens(error.message));
    return false;
  }
  final runId = '${_timestamp()}-$pid';
  RunLog openLog(String name) => _openLog('$runId-$name.log');
  final simulationLog = openLog('simulation');
  if (attached case final urls?) {
    return _withLogs([
      simulationLog,
    ], () => _runInRunningEnvironment(urls, simulationLog));
  }
  final environmentLog = openLog('environment');
  return _withLogs([
    environmentLog,
    simulationLog,
  ], () => _runInNewEnvironment(environmentLog, simulationLog));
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

RunLog _openLog(String fileName) => RunLog(
  Directory.current.uri.resolve('$_logDirectory/$fileName').toFilePath(),
);

void _reportFailure(String text, List<RunLog> logs) {
  stderr.writeln(maskTokens(text));
  for (final log in logs) {
    stderr.writeln('Log: ${log.path}');
  }
}

Future<bool> _runInRunningEnvironment(
  SimulationUrls urls,
  RunLog simulationLog,
) async {
  stdout.writeln('Environment: using the running one at ${urls.controlUrl}');
  try {
    return await _runSimulation(urls, simulationLog: simulationLog);
  } finally {
    stdout.writeln('Environment: left running');
  }
}

Future<bool> _runInNewEnvironment(
  RunLog environmentLog,
  RunLog simulationLog,
) async {
  final starting = ProgressLine('Environment: starting');
  final startTime = Stopwatch()..start();
  ChildProcess? dotnetTest;
  var containersBefore = <String>{};
  var passed = false;
  var stopped = true;
  try {
    final SimulationUrls urls;
    try {
      await _build(environmentLog);
      containersBefore = await _containerIds();
      dotnetTest = await ChildProcess.start(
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
        onLine: environmentLog.add,
      );
      urls = await waitForUrls(
        dotnetTest.lines,
        exitCode: dotnetTest.exitCode,
        deadline: environmentStartDeadline - startTime.elapsed,
      );
      final environment = await readProcessIdentities([dotnetTest.processId]);
      if (await findTestHost(environment.single) == null) {
        throw const EnvironmentStartException('The test host was not found.');
      }
    } on Object catch (error, stackTrace) {
      starting.end();
      stdout.writeln('Environment: failed to start');
      _reportFailure(['$error', ...environmentLog.tail].join('\n'), [
        environmentLog,
      ]);
      environmentLog.add('$error\n$stackTrace');
      return false;
    }
    starting.end();
    stdout.writeln('Environment: ready');
    passed = await _runSimulation(
      urls,
      environmentLog: environmentLog,
      simulationLog: simulationLog,
    );
  } finally {
    starting.end();
    if (dotnetTest != null) {
      stopped = await _stop(dotnetTest, containersBefore, environmentLog);
    }
  }
  return passed && stopped;
}

Future<void> _build(RunLog log) async {
  final build = await ChildProcess.start(
    'dotnet',
    // Build servers would outlive the command.
    ['build', _testProject, '--disable-build-servers'],
    workingDirectory: _backendDirectory,
    onLine: log.add,
  );
  final code = await build.exitCode.timeout(
    environmentStartDeadline,
    onTimeout: () {
      build.kill();
      throw const EnvironmentStartException(
        'The environment was not built before the deadline.',
      );
    },
  );
  await build.drain();
  if (code != 0) {
    throw const EnvironmentStartException(
      'The build of the environment failed.',
    );
  }
}

Future<bool> _runSimulation(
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
    final simulation = await ChildProcess.start(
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
  if (code == 0) {
    stdout.writeln('Simulation: passed');
    return true;
  }
  stdout.writeln('Simulation: failed');
  _reportFailure(failureText(events: events), [?environmentLog, simulationLog]);
  return false;
}

/// Ends only [dotnetTest]: its test host then disposes the containers itself,
/// which it cannot do when the whole process tree is killed.
Future<bool> _stop(
  ChildProcess dotnetTest,
  Set<String> containersBefore,
  RunLog log,
) async {
  int? testHost;
  var containers = <String>{};
  final environment = (await readProcessIdentities([dotnetTest.processId]))
      .single;

  Future<bool> isTestHostGone() async {
    try {
      final found = await findTestHost(environment);
      testHost = found?.pid;
      return found == null;
    } on Object catch (error) {
      log.add('$error');
      return false;
    }
  }

  Future<bool> areContainersGone() async {
    try {
      containers = (await _containerIds([
        '--filter',
        'label=org.testcontainers.session-id',
      ])).difference(containersBefore);
      return containers.isEmpty;
    } on Object catch (error) {
      log.add('$error');
      return false;
    }
  }

  await isTestHostGone();
  dotnetTest.kill();
  await isTestHostGone();
  await dotnetTest.drain();

  final stopTime = Stopwatch()..start();
  var cleanChecks = 0;
  while (cleanChecks < 2 && stopTime.elapsed < _stopDeadline) {
    final testHostGone = await isTestHostGone();
    final containersGone = await areContainersGone();
    cleanChecks = testHostGone && containersGone ? cleanChecks + 1 : 0;
    await Future<void>.delayed(const Duration(seconds: 1));
  }
  if (cleanChecks == 2) {
    stdout.writeln('Environment: stopped');
    return true;
  }
  stderr.writeln('The environment could not be confirmed as stopped.');
  if (testHost case final processId?) {
    stderr.writeln('Test host process left: $processId');
  }
  if (containers.isNotEmpty) {
    stderr.writeln('Containers left: ${containers.join(' ')}');
  }
  stderr.writeln('Log: ${log.path}');
  return false;
}

Future<Set<String>> _containerIds([List<String> filter = const []]) async => {
  ...(await readOutput('docker', [
    'ps',
    '-aq',
    ...filter,
  ])).split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty),
};
