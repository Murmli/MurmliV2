import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';
import 'id_diff.dart';
import 'reveal_transition.dart';

// Above this many operations per update, one controller per row costs more than the motion is worth
const _maximumAnimatedOperations = 24;

class DiffSliverList<T> extends StatefulWidget {
  const DiffSliverList({
    required this.items,
    required this.idOf,
    required this.itemBuilder,
    this.latestItemOf,
    super.key,
  });

  final List<T> items;
  final String Function(T item) idOf;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final T Function(T removedItem)? latestItemOf;

  @override
  State<DiffSliverList<T>> createState() => _DiffSliverListState<T>();
}

class _DiffSliverListState<T> extends State<DiffSliverList<T>> {
  final _listKey = GlobalKey<SliverAnimatedListState>();
  late List<T> _items = widget.items;
  late Map<String, int> _indexById = _indexByIdOf(widget.items);

  Map<String, int> _indexByIdOf(List<T> items) => {
    for (final (index, item) in items.indexed) widget.idOf(item): index,
  };

  @override
  void didUpdateWidget(DiffSliverList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousItems = _items;
    _items = widget.items;
    _indexById = _indexByIdOf(_items);
    final previousIds = previousItems.map(widget.idOf).toList();
    final nextIds = _items.map(widget.idOf).toList();
    if (listEquals(previousIds, nextIds)) {
      return;
    }
    final (:removedIndices, :insertedIndices) = diffIds(previousIds, nextIds);
    final duration =
        removedIndices.length + insertedIndices.length >
            _maximumAnimatedOperations
        ? Duration.zero
        : AppMotion.short(context);
    final list = _listKey.currentState!;
    for (final index in removedIndices) {
      final removedItem = previousItems[index];
      final exitingItem = widget.latestItemOf?.call(removedItem) ?? removedItem;
      list.removeItem(
        index,
        (context, animation) => _CurvedReveal(
          key: ValueKey(widget.idOf(exitingItem)),
          animation: animation,
          isExiting: true,
          child: widget.itemBuilder(context, exitingItem, index),
        ),
        duration: duration,
      );
    }
    for (final index in insertedIndices) {
      list.insertItem(index, duration: duration);
    }
  }

  @override
  Widget build(BuildContext context) => SliverAnimatedList(
    key: _listKey,
    initialItemCount: _items.length,
    findChildIndexCallback: (key) =>
        key is ValueKey<String> ? _indexById[key.value] : null,
    itemBuilder: (context, index, animation) {
      final item = _items[index];
      return _CurvedReveal(
        key: ValueKey(widget.idOf(item)),
        animation: animation,
        child: widget.itemBuilder(context, item, index),
      );
    },
  );
}

class _CurvedReveal extends StatefulWidget {
  const _CurvedReveal({
    required this.animation,
    required this.child,
    this.isExiting = false,
    super.key,
  });

  final Animation<double> animation;
  final bool isExiting;
  final Widget child;

  @override
  State<_CurvedReveal> createState() => _CurvedRevealState();
}

class _CurvedRevealState extends State<_CurvedReveal> {
  late CurvedAnimation _curved = _curve(widget.animation);

  CurvedAnimation _curve(Animation<double> parent) => CurvedAnimation(
    parent: parent,
    curve: AppMotion.curve,
    reverseCurve: AppMotion.reverseCurve,
  );

  @override
  void didUpdateWidget(_CurvedReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      _curved.dispose();
      _curved = _curve(widget.animation);
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: widget.isExiting,
    child: ExcludeSemantics(
      excluding: widget.isExiting,
      child: RevealTransition(animation: _curved, child: widget.child),
    ),
  );
}
