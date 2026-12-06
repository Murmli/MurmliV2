import 'dart:math';

import 'package:app/app/ui_kit/components/motion/id_diff.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _apply(List<String> previousIds, List<String> nextIds) {
  final diff = diffIds(previousIds, nextIds);
  final result = [...previousIds];
  for (final index in diff.removedIndices) {
    result.removeAt(index);
  }
  for (final index in diff.insertedIndices) {
    result.insert(index, nextIds[index]);
  }
  return result;
}

List<String> _ids(String letters) =>
    letters.split('').where((letter) => letter != ' ').toList();

void main() {
  group('diffIds', () {
    test('unchanged ids return no removals and no insertions', () {
      final diff = diffIds(_ids('abc'), _ids('abc'));

      expect(diff.removedIndices, isEmpty);
      expect(diff.insertedIndices, isEmpty);
    });

    test('two empty lists return no removals and no insertions', () {
      final diff = diffIds([], []);

      expect(diff.removedIndices, isEmpty);
      expect(diff.insertedIndices, isEmpty);
    });

    test('only removals return the removed indices descending', () {
      final diff = diffIds(_ids('abcde'), _ids('bd'));

      expect(diff.removedIndices, [4, 2, 0]);
      expect(diff.insertedIndices, isEmpty);
    });

    test('only insertions return the inserted indices ascending', () {
      final diff = diffIds(_ids('bd'), _ids('abcde'));

      expect(diff.removedIndices, isEmpty);
      expect(diff.insertedIndices, [0, 2, 4]);
    });

    test('removals and insertions together return both index lists', () {
      final diff = diffIds(_ids('abc'), _ids('bxc'));

      expect(diff.removedIndices, [0]);
      expect(diff.insertedIndices, [1]);
    });

    test('a swap of neighbours moves one row only', () {
      final diff = diffIds(_ids('abc'), _ids('bac'));

      expect(diff.removedIndices, hasLength(1));
      expect(diff.insertedIndices, hasLength(1));
    });

    test('a rotation moves the single row and keeps the stable run', () {
      final diff = diffIds(_ids('abcd'), _ids('bcda'));

      expect(diff.removedIndices, [0]);
      expect(diff.insertedIndices, [3]);
    });

    test('a full reversal keeps the longest stable run of one row', () {
      final diff = diffIds(_ids('abcd'), _ids('dcba'));

      expect(diff.removedIndices, hasLength(3));
      expect(diff.insertedIndices, hasLength(3));
    });

    test('a replaced list removes all and inserts all', () {
      final diff = diffIds(_ids('abc'), _ids('xyz'));

      expect(diff.removedIndices, [2, 1, 0]);
      expect(diff.insertedIndices, [0, 1, 2]);
    });

    test('random list pairs applied as diff yield the next list', () {
      final random = Random(20261206);
      const pool = 'abcdefghijklmnop';
      for (var round = 0; round < 500; round++) {
        final previousIds = (pool.split(
          '',
        )..shuffle(random)).take(random.nextInt(pool.length + 1)).toList();
        final nextIds = (pool.split(
          '',
        )..shuffle(random)).take(random.nextInt(pool.length + 1)).toList();

        final diff = diffIds(previousIds, nextIds);

        expect(
          _apply(previousIds, nextIds),
          nextIds,
          reason: '$previousIds -> $nextIds',
        );
        expect(
          diff.removedIndices,
          orderedEquals(
            <int>[...diff.removedIndices]..sort((left, right) => right - left),
          ),
          reason: 'removed descending for $previousIds -> $nextIds',
        );
        expect(
          diff.insertedIndices,
          orderedEquals(<int>[...diff.insertedIndices]..sort()),
          reason: 'inserted ascending for $previousIds -> $nextIds',
        );
      }
    });

    test(
      'random reorders of the same ids remove and insert equally many rows',
      () {
        final random = Random(7);
        for (var round = 0; round < 200; round++) {
          final previousIds = List.generate(12, (index) => 'id$index');
          final nextIds = [...previousIds]..shuffle(random);

          final diff = diffIds(previousIds, nextIds);

          expect(diff.removedIndices.length, diff.insertedIndices.length);
          expect(_apply(previousIds, nextIds), nextIds);
        }
      },
    );
  });
}
