import 'package:flutter_test/flutter_test.dart';

import '../../checks/recorded_exchanges.dart';
import 'restore_effects.dart';

Json _create(String listId) =>
    listCommand('create $listId', kind: 'create', listId: listId);

Json _delete(String listId) =>
    listCommand('delete $listId', kind: 'delete', listId: listId);

void main() {
  late ExchangeRecorder recorder;

  setUp(() => recorder = ExchangeRecorder());

  test('restoreEffectsIn_ListsOfTheDiscardedTime_CountsThoseThatExisted', () {
    recorder
      ..record(commands: [_create('old')])
      ..record(
        commands: [_create('old'), _create('lost'), _create('deleted')],
        results: [
          repeatedResultOf(_create('old'), 'applied'),
          resultOf(_create('lost'), 'applied'),
          resultOf(_create('deleted'), 'applied'),
        ],
      )
      ..record(commands: [_delete('deleted')])
      ..record(commands: [_create('new')]);

    expect(
      restoreEffectsIn(
        recorder.book.exchanges,
        exchangeCountAtSnapshot: 1,
        exchangeCountAtRestore: 3,
      ),
      [RestoreEffect.lostList],
    );
  });

  test('restoreEffectsIn_RepeatedCommands_CountsOnlyForgottenOnes', () {
    final known = itemCommand('known', kind: 'delete');
    final forgotten = itemCommand('forgotten', kind: 'delete');
    recorder
      ..record(commands: [known], isReceived: false)
      ..book.noteServerSnapshot()
      ..record(
        commands: [known, forgotten],
        results: [
          repeatedResultOf(known, 'applied'),
          resultOf(forgotten, 'applied'),
        ],
        isReceived: false,
      )
      ..book.noteServerRestore()
      ..record(
        commands: [known, forgotten],
        results: [
          repeatedResultOf(known, 'applied'),
          resultOf(forgotten, 'applied'),
        ],
      );

    expect(
      restoreEffectsIn(
        recorder.book.exchanges,
        exchangeCountAtSnapshot: 1,
        exchangeCountAtRestore: 2,
      ),
      [RestoreEffect.commandDecidedAnew],
    );
  });
}
