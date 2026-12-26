import 'package:flutter_test/flutter_test.dart';

import 'api_instances.dart';

final _urls = [
  Uri.parse('http://127.0.0.1:1'),
  Uri.parse('http://127.0.0.1:2'),
];

void main() {
  List<Uri> syncTargetsOf(int seed) {
    final instances = ApiInstances(apiUrlsOfSeed(seed, _urls));
    return [for (var index = 0; index < 4; index++) instances.nextForSync()];
  }

  test('an odd seed sends the sync requests of a device to both instances in '
      'turn', () {
    expect(syncTargetsOf(3), [..._urls, ..._urls]);
  });

  test('an even seed sends every sync request to the first instance', () {
    expect(syncTargetsOf(4), List.filled(4, _urls.first));
  });
}
