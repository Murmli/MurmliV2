/// `null` when [read] cannot read one of the [values].
List<Element>? readAll<Element extends Object>(
  List<Object?> values,
  Element? Function(Object? value) read,
) {
  final elements = values.map(read).nonNulls.toList();
  return elements.length == values.length ? elements : null;
}

/// A time in Unix milliseconds, `null` for anything else. `DateTime` throws
/// beyond the range checked here.
DateTime? readTime(Object? value) =>
    value is int && value.abs() <= 8640000000000000
    ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
    : null;
