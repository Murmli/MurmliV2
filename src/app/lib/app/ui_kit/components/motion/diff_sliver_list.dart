import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_motion.dart';
import '../../hooks/use_curved_animation.dart';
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
  var _listKey = GlobalKey<SliverAnimatedListState>();
  final _exitingIds = <String>{};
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
    final removedIds = {for (final index in removedIndices) previousIds[index]};
    final insertedIds = {for (final index in insertedIndices) nextIds[index]};
    // One id must never be live twice in a SliverAnimatedList, so a move or the return of an exiting id
    // rebuilds the list without animation; an exit whose row never builds (off screen) stays in the set,
    // which only skips the animation of its return
    if (removedIds.any(insertedIds.contains) ||
        insertedIds.any(_exitingIds.contains)) {
      _listKey = GlobalKey<SliverAnimatedListState>();
      _exitingIds.clear();
      return;
    }
    final duration =
        removedIndices.length + insertedIndices.length >
            _maximumAnimatedOperations
        ? Duration.zero
        : AppMotion.medium(context);
    final list = _listKey.currentState!;
    for (final index in removedIndices) {
      final removedItem = previousItems[index];
      final exitingItem = widget.latestItemOf?.call(removedItem) ?? removedItem;
      final exitingId = previousIds[index];
      if (duration > Duration.zero) {
        _exitingIds.add(exitingId);
      }
      list.removeItem(
        index,
        (context, animation) => _CurvedReveal(
          key: ValueKey(exitingId),
          animation: animation,
          onExited: () => _exitingIds.remove(exitingId),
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

class _CurvedReveal extends HookWidget {
  const _CurvedReveal({
    required this.animation,
    required this.child,
    this.onExited,
    super.key,
  });

  final Animation<double> animation;
  final VoidCallback? onExited;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = useCurvedAnimation(animation);
    useEffect(() {
      void handleStatus(AnimationStatus status) {
        if (status.isDismissed) {
          onExited?.call();
        }
      }

      animation.addStatusListener(handleStatus);
      return () => animation.removeStatusListener(handleStatus);
    }, [animation, onExited]);
    final isExiting = onExited != null;
    return IgnorePointer(
      ignoring: isExiting,
      child: ExcludeSemantics(
        excluding: isExiting,
        child: RevealTransition(animation: curved, child: child),
      ),
    );
  }
}
