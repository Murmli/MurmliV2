import 'package:flutter_test/flutter_test.dart';

import '../../recording/token_state.dart';
import '../recorded_exchanges.dart';
import 'version_rule.dart';

const _list = '0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90';
const _otherList = 'aabbccdd-eeff-4011-8022-334455667788';

void main() {
  late VersionRule rule;

  setUp(() => rule = VersionRule());

  List<String> receive(
    Map<String, ScopeVersion> versions, {
    String deviceName = 'device a',
    int databaseIdentity = 1,
  }) => rule.check(
    deviceName,
    TokenState.decode(tokenOf(versions, databaseIdentity: databaseIdentity)),
  );

  test('check_LowerVersion_NamesDeviceScopeAndVersions', () {
    receive({
      _list: (epoch: 7, version: 5),
      _otherList: (epoch: 7, version: 1),
    });

    expect(
      receive({
        _list: (epoch: 7, version: 4),
        _otherList: (epoch: 7, version: 1),
      }),
      ['versions: device a: the scope $_list went back from version 5 to 4'],
    );
  });

  test('check_EqualOrHigherVersion_Passes', () {
    receive({_list: (epoch: 7, version: 5)});

    expect(receive({_list: (epoch: 7, version: 5)}), isEmpty);
    expect(receive({_list: (epoch: 7, version: 6)}), isEmpty);
  });

  test('check_LowerVersionAfterAnswerWithoutTheScope_IsReported', () {
    receive({_list: (epoch: 7, version: 5)});
    receive({});

    expect(receive({_list: (epoch: 7, version: 4)}), hasLength(1));
  });

  test('check_LowerVersionElsewhere_Passes', () {
    receive({_list: (epoch: 7, version: 5)});

    expect(receive({_list: (epoch: 8, version: 1)}), isEmpty);
    expect(
      receive({_list: (epoch: 7, version: 1)}, databaseIdentity: 2),
      isEmpty,
    );
    expect(
      receive({_list: (epoch: 7, version: 1)}, deviceName: 'device b'),
      isEmpty,
    );
  });
}
