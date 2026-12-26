import 'dart:async';
import 'dart:io';

const apiUrlsVariable = 'SYNC_SIMULATION_API_URLS';
const controlUrlVariable = 'SYNC_SIMULATION_CONTROL_URL';

/// A single seed such as `17` or a range such as `1-200`.
const seedsVariable = 'SYNC_SIMULATION_SEEDS';
const stepsVariable = 'SYNC_SIMULATION_STEPS';

/// Names of modes, separated by commas.
const modesVariable = 'SYNC_SIMULATION_MODES';

/// Covers the build and the start of the environment.
const environmentStartDeadline = Duration(minutes: 5);
const environmentStartDeadlinePassed = EnvironmentStartException(
  'No environment after 5 minutes',
);

typedef SimulationUrls = ({List<Uri> apiUrls, Uri controlUrl});

bool isLoopback(String host) =>
    host == 'localhost' ||
    (InternetAddress.tryParse(host)?.isLoopback ?? false);

SimulationUrls readSimulationUrls({
  required String apiUrls,
  required String controlUrl,
}) => (
  apiUrls: [
    for (final address in apiUrls.split(','))
      _loopbackUrl(address, apiUrlsVariable),
  ],
  controlUrl: _loopbackUrl(controlUrl, controlUrlVariable),
);

/// The running environment the variables name, or null when neither is set.
SimulationUrls? readAttachedUrls(Map<String, String> environment) {
  final apiUrls = environment[apiUrlsVariable] ?? '';
  final controlUrl = environment[controlUrlVariable] ?? '';
  if (apiUrls.isEmpty && controlUrl.isEmpty) {
    return null;
  }
  if (apiUrls.isEmpty || controlUrl.isEmpty) {
    final missing = apiUrls.isEmpty ? apiUrlsVariable : controlUrlVariable;
    throw FormatException(
      '$missing is not set. A running environment needs both variables.',
    );
  }
  return readSimulationUrls(apiUrls: apiUrls, controlUrl: controlUrl);
}

Uri _loopbackUrl(String address, String variable) {
  final url = Uri.tryParse(address);
  if (url == null ||
      url.scheme != 'http' ||
      !isLoopback(url.host) ||
      !url.hasPort) {
    throw FormatException(
      '$variable needs http addresses on this machine with a port, '
      'not "$address".',
    );
  }
  return url;
}

final _containerCreated = RegExp('Docker container ([0-9a-f]{12}) created');

String? readContainerId(String line) =>
    _containerCreated.firstMatch(line)?.group(1);

class EnvironmentStartException implements Exception {
  const EnvironmentStartException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Keeps listening after the addresses arrived, because an undrained pipe
/// blocks the process that writes [lines].
Future<SimulationUrls> waitForUrls(
  Stream<String> lines, {
  required Future<int> exitCode,
  required Duration deadline,
}) {
  final urls = Completer<SimulationUrls>();
  void fail(Object error) {
    if (!urls.isCompleted) {
      urls.completeError(error);
    }
  }

  final timer = Timer(deadline, () => fail(environmentStartDeadlinePassed));
  String? apiUrls;
  String? controlUrl;
  lines.listen((line) {
    if (line.startsWith('export $apiUrlsVariable=')) {
      apiUrls = line.substring(line.indexOf('=') + 1);
    } else if (line.startsWith('export $controlUrlVariable=')) {
      controlUrl = line.substring(line.indexOf('=') + 1);
    }
    if ((apiUrls, controlUrl) case (final apiUrls?, final controlUrl?)
        when !urls.isCompleted) {
      try {
        urls.complete(
          readSimulationUrls(apiUrls: apiUrls, controlUrl: controlUrl),
        );
      } on FormatException catch (error) {
        fail(error);
      }
    }
  });
  unawaited(
    exitCode.then(
      (code) => fail(
        EnvironmentStartException(
          'The environment ended with exit code $code before it was ready.',
        ),
      ),
    ),
  );
  return urls.future.whenComplete(timer.cancel);
}
