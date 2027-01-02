import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/flavor/app_endpoints_provider.dart';
import 'package:app/app/core/flavor/flavor.dart';
import 'package:app/app/core/flavor/flavor_provider.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../helpers/authentication.dart';
import 'checks/recorded_exchanges.dart';
import 'device/simulated_device.dart';
import 'environment/accounts/fake_auth.dart';
import 'environment/accounts/simulated_user.dart';
import 'environment/api_instances.dart';
import 'environment/loopback_guard.dart';
import 'environment/routed_secure_storage.dart';
import 'environment/sharing/invitation_secrets.dart';
import 'environment/simulation_bootstrap.dart';
import 'environment/simulation_clock.dart';
import 'environment/simulation_environment.dart';
import 'recording/sync_book.dart';

final unusedAddress = Uri.parse('http://127.0.0.1:1');
final simulationStart = DateTime.utc(2026);

void prepareDevicePlatform() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  FlutterSecureStorage.setMockInitialValues(RoutedSecureStorage());
}

LoopbackGuard installLoopbackGuard() {
  final guard = LoopbackGuard();
  HttpOverrides.global = LoopbackOnlyHttpOverrides(guard);
  addTearDown(() => HttpOverrides.global = null);
  return guard;
}

SimulationClock clockControlledAt(Uri controlUrl) => SimulationClock(
  SimulationEnvironment(apiUrls: [unusedAddress], controlUrl: controlUrl),
  now: simulationStart,
);

Uri addressOf(HttpServer server) =>
    Uri.parse('http://${server.address.address}:${server.port}');

typedef ServedAnswer = ({int statusCode, String body});

/// A request [answerSharing] does not answer goes to [answer].
Future<HttpServer> serveOnLoopback(
  FutureOr<String> Function(String path, String body) answer, {
  FutureOr<ServedAnswer?> Function(HttpRequest request, String body)?
  answerSharing,
  int Function()? readSyncStatus,
  int cleanupStatus = 204,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final body = await utf8.decodeStream(request);
    final path = request.uri.path;
    if (path == '/v1/sync') {
      request.response.statusCode = readSyncStatus?.call() ?? 200;
    } else if (path == '/cleanup') {
      request.response.statusCode = cleanupStatus;
    }
    request.response.headers
      ..contentType = ContentType.json
      ..set('answered-path', path);
    final sharing = await answerSharing?.call(request, body);
    if (sharing != null) {
      request.response.statusCode = sharing.statusCode;
    }
    if (sharing?.statusCode != HttpStatus.noContent) {
      request.response.write(sharing?.body ?? await answer(path, body));
    }
    await request.response.close();
  });
  return server;
}

Future<SimulationBootstrap> startServerlessSimulation() async {
  final controlUrl = addressOf(
    await serveOnLoopback(
      (_, _) =>
          jsonEncode({'serverTime': simulationStart.millisecondsSinceEpoch}),
    ),
  );
  return SimulationBootstrap.start(
    SimulationEnvironment(apiUrls: [unusedAddress], controlUrl: controlUrl),
    apiUrls: [unusedAddress],
  );
}

String syncResponseWith(List<Json> results) => jsonEncode({
  'results': results,
  'scopes': <Object>[],
  'removedScopes': <Object>[],
  'coversAllScopes': true,
  'token': tokenOf(const {}),
  'hasMore': false,
  'serverTime': simulationStart.millisecondsSinceEpoch,
});

/// Applies every command once, whichever request brings it.
class CommandServer {
  final receivedCommands = <List<Json>>[];
  final _processedIds = <Object?>{};

  String process(String body) {
    final request = jsonDecode(body) as Json;
    final commands = (request['commands']! as List<Object?>).cast<Json>();
    receivedCommands.add(commands);
    return syncResponseWith([
      for (final command in commands)
        _processedIds.add(command['id'])
            ? resultOf(command, 'applied')
            : repeatedResultOf(command, 'applied'),
    ]);
  }
}

Future<SimulatedDevice> bootDevice({
  required LoopbackGuard guard,
  String name = 'device a',
  List<Uri>? apiUrls,
  SimulationClock? clock,
  Duration clockOffset = Duration.zero,
}) async {
  final endpoints = ProviderContainer.test(
    overrides: [flavorProvider.overrideWithValue(Flavor.local)],
  ).read(appEndpointsProvider);
  final device = SimulatedDevice(
    name: name,
    user: SimulatedUser(defaultUserName),
    apiInstances: ApiInstances(apiUrls ?? [unusedAddress]),
    auth: FakeAuth(
      origin: endpoints.auth,
      issueToken: (subject) async => jsonWebTokenIssuedAt(simulationStart),
      guard: guard,
    ),
    clock: clock ?? clockControlledAt(unusedAddress),
    clockOffset: clockOffset,
    guard: guard,
    book: SyncBook(),
    invitationSecrets: InvitationSecrets(),
  );
  await device.boot();
  addTearDown(device.close);
  return device;
}
