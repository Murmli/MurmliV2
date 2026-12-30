import 'package:flutter_test/flutter_test.dart';

import 'random_server_event.dart';

void main() {
  List<RandomServerEvent> draw(int seed, int count) {
    final generator = RandomServerEventGenerator(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a seed keeps the events it had in earlier versions', () {
    expect(draw(17, 2), [
      (
        occurrence: 2903319205,
        kind: 2215750612,
        target: 406695051,
        content: 2345883415,
        user: 3026468530,
      ),
      (
        occurrence: 75536380,
        kind: 1385058988,
        target: 740844159,
        content: 255639209,
        user: 3990848523,
      ),
    ]);
  });

  test('the server writes at one step in twelve', () {
    const count = 60000;

    expect(
      draw(17, count).map(pickServerEvent).nonNulls.length,
      closeTo(count / 12, count * 0.005),
    );
  });

  group('pickServerEventKind', () {
    Set<ServerEventKind?> pickAll({
      required int createdNoteCount,
      required bool hasTarget,
    }) => {
      for (var value = 0; value < 100; value++)
        pickServerEventKind(
          value,
          createdNoteCount: createdNoteCount,
          hasTarget: hasTarget,
        ),
    };

    test('a target allows every kind', () {
      expect(
        pickAll(createdNoteCount: 9, hasTarget: true),
        ServerEventKind.values.toSet(),
      );
    });

    test('without a target the server can only create', () {
      expect(pickAll(createdNoteCount: 0, hasTarget: false), {
        ServerEventKind.createNote,
      });
    });

    test('the server creates no eleventh note', () {
      expect(
        pickAll(createdNoteCount: 10, hasTarget: true),
        ServerEventKind.values.toSet().difference({ServerEventKind.createNote}),
      );
      expect(pickAll(createdNoteCount: 10, hasTarget: false), {null});
    });
  });
}
