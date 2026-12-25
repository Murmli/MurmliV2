import 'random_step.dart';

class ActionCounts {
  final _counts = <RandomAction, int>{};

  Iterable<RandomAction> get missing =>
      RandomAction.values.where((action) => !_counts.containsKey(action));

  void add(RandomAction action) =>
      _counts.update(action, (count) => count + 1, ifAbsent: () => 1);

  @override
  String toString() => [
    for (final action in RandomAction.values)
      if (_counts[action] case final count?) '${action.name} $count',
  ].join(', ');
}
