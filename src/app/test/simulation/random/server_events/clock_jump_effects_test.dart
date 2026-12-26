import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import 'clock_jump_effects.dart';

const _known = '0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90';
const _new = '1f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c91';

final _rename = itemCommand('rename', kind: 'setFields', fields: {'name': 'A'});
final _delete = listCommand('delete list', kind: 'delete');

void main() {
  late ExchangeRecorder recorder;

  setUp(() => recorder = ExchangeRecorder());

  List<ClockJumpEffect> effects({int? exchangeCountAtJump}) => effectsIn(
    recorder.book.exchanges,
    exchangeCountAtJump: exchangeCountAtJump,
  ).toList();

  test('effectsIn_FullStates_TellsNewScopesFromKnownOnes', () {
    recorder
      ..record(token: tokenOf({_known: (epoch: 1, version: 1)}))
      ..record(scopes: [listBlock(_known), listBlock(_new, fullState: true)])
      ..record(token: tokenOf({_known: (epoch: 1, version: 1)}))
      ..record(scopes: [listBlock(_known, fullState: true)]);

    expect(effects(), [
      ClockJumpEffect.fullStateOfNewScope,
      ClockJumpEffect.fullStateOfKnownScope,
    ]);
  });

  test('effectsIn_AnswerThatCoversAllScopes_CountsNoFullState', () {
    recorder.record(
      scopes: [listBlock(_known, fullState: true)],
      coversAllScopes: true,
    );

    expect(effects(), isEmpty);
  });

  test('effectsIn_DecisionsAcrossTheJump_CountsEachForgottenCommandOnce', () {
    recorder
      ..record(commands: [_rename, _delete], isReceived: false)
      ..book.noteClockJump()
      ..record(
        commands: [_rename, _delete],
        results: [
          resultOf(_rename, 'rejected', reason: 'tooOld'),
          repeatedResultOf(_delete, 'applied'),
        ],
        isReceived: false,
      )
      ..record(
        commands: [_rename],
        results: [repeatedResultOf(_rename, 'rejected', reason: 'tooOld')],
      );

    expect(effects(exchangeCountAtJump: 1), [
      ClockJumpEffect.commandDecidedAnew,
    ]);
  });
}
