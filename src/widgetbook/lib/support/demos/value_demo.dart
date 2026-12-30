import 'package:material_ui/material_ui.dart';

class ValueDemo<T> extends StatefulWidget {
  // Widgetbook keeps state across use cases with the same tree shape; without a
  // distinct key one demo would show the value of another.
  const ValueDemo({
    required this.initialValue,
    required this.builder,
    required Key super.key,
  });

  final T initialValue;
  final Widget Function(
    BuildContext context,
    T value,
    ValueChanged<T> onChanged,
  )
  builder;

  @override
  State<ValueDemo<T>> createState() => _ValueDemoState<T>();
}

class _ValueDemoState<T> extends State<ValueDemo<T>> {
  late T _value = widget.initialValue;

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _value,
    (value) => setState(() => _value = value),
  );
}
