import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/environment.dart';

void main() {
  const apiUrls = 'http://127.0.0.1:5020,http://localhost:5021';
  const controlUrl = 'http://127.0.0.1:5030';
  final urls = (
    apiUrls: [
      Uri.parse('http://127.0.0.1:5020'),
      Uri.parse('http://localhost:5021'),
    ],
    controlUrl: Uri.parse(controlUrl),
  );

  void expectUrls(SimulationUrls? actual) {
    expect(actual?.apiUrls, urls.apiUrls);
    expect(actual?.controlUrl, urls.controlUrl);
  }

  Matcher throwsFormatExceptionNaming(String text) => throwsA(
    isA<FormatException>().having(
      (error) => error.message,
      'message',
      contains(text),
    ),
  );

  Matcher throwsStartExceptionNaming(String text) => throwsA(
    isA<EnvironmentStartException>().having(
      (error) => error.message,
      'message',
      contains(text),
    ),
  );

  group('readSimulationUrls', () {
    test('two loopback API addresses and a control address are read', () {
      expectUrls(readSimulationUrls(apiUrls: apiUrls, controlUrl: controlUrl));
    });

    for (final address in [
      'http://192.0.2.1:5020',
      'https://127.0.0.1:5020',
      'http://127.0.0.1',
    ]) {
      test('the address $address is rejected and named', () {
        expect(
          () => readSimulationUrls(apiUrls: address, controlUrl: controlUrl),
          throwsFormatExceptionNaming(address),
        );
      });
    }

    test('an empty list of API addresses is rejected with its variable', () {
      expect(
        () => readSimulationUrls(apiUrls: '', controlUrl: controlUrl),
        throwsFormatExceptionNaming(apiUrlsVariable),
      );
    });
  });

  group('readContainerId', () {
    test('the line of a created container gives its id', () {
      expect(
        readContainerId(
          '[testcontainers.org 00:00:03.21] '
          'Docker container 0123456789ab created',
        ),
        '0123456789ab',
      );
    });

    test('another line gives nothing', () {
      expect(
        readContainerId(
          '[testcontainers.org 00:00:03.21] '
          'Docker container 0123456789ab ready',
        ),
        isNull,
      );
    });
  });

  group('waitForUrls', () {
    const apiLine = 'export $apiUrlsVariable=$apiUrls';
    const controlLine = 'export $controlUrlVariable=$controlUrl';
    const longDeadline = Duration(minutes: 1);
    final running = Completer<int>().future;

    test('both lines among other lines give the addresses', () async {
      expectUrls(
        await waitForUrls(
          Stream.fromIterable([
            'Running tests',
            apiLine,
            'info: listening',
            controlLine,
          ]),
          exitCode: running,
          deadline: longDeadline,
        ),
      );
    });

    test('a fail line before them does not end the wait', () async {
      expectUrls(
        await waitForUrls(
          Stream.fromIterable([
            'fail: Microsoft.EntityFrameworkCore[1]',
            apiLine,
            controlLine,
          ]),
          exitCode: running,
          deadline: longDeadline,
        ),
      );
    });

    test('a process that ends before both lines is an error', () {
      expect(
        waitForUrls(
          Stream.fromIterable([apiLine]),
          exitCode: Future.value(3),
          deadline: longDeadline,
        ),
        throwsStartExceptionNaming('exit code 3'),
      );
    });

    test('a passed deadline is an error', () {
      expect(
        waitForUrls(
          const Stream.empty(),
          exitCode: running,
          deadline: const Duration(milliseconds: 5),
        ),
        throwsStartExceptionNaming('No environment after 5 minutes'),
      );
    });
  });

  group('readAttachedUrls', () {
    test('without variables there is no running environment', () {
      expect(readAttachedUrls({}), isNull);
    });

    test('empty variables count as not set', () {
      expect(
        readAttachedUrls({apiUrlsVariable: '', controlUrlVariable: ''}),
        isNull,
      );
    });

    test('both variables give the addresses', () {
      expectUrls(
        readAttachedUrls({
          apiUrlsVariable: apiUrls,
          controlUrlVariable: controlUrl,
        }),
      );
    });

    test('a missing control address is named', () {
      expect(
        () => readAttachedUrls({apiUrlsVariable: apiUrls}),
        throwsFormatExceptionNaming('$controlUrlVariable is not set'),
      );
    });

    test('missing API addresses are named', () {
      expect(
        () => readAttachedUrls({controlUrlVariable: controlUrl}),
        throwsFormatExceptionNaming('$apiUrlsVariable is not set'),
      );
    });
  });
}
