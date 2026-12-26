class OccurrenceCounts<T extends Enum> {
  OccurrenceCounts(this._values);

  final List<T> _values;
  final _counts = <T, int>{};

  void add(T value) =>
      _counts.update(value, (count) => count + 1, ifAbsent: () => 1);

  String describeWithMissing() {
    final missing = [
      for (final value in _values)
        if (!_counts.containsKey(value)) value.name,
    ];
    return '$this; never: ${missing.isEmpty ? 'none' : missing.join(', ')}';
  }

  @override
  String toString() => [
    for (final value in _values)
      if (_counts[value] case final count?) '${value.name} $count',
  ].join(', ');
}
