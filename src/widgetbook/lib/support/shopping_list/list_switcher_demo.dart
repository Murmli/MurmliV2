import 'dart:async';

import 'package:app/app/features/shopping_list/models/lists/shopping_list_choices.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/lists/vanished_shopping_list.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_name_dialog.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';

class ListSwitcherDemo extends StatefulWidget {
  const ListSwitcherDemo({
    required this.initialChoices,
    this.vanished,
    super.key,
  });

  final ShoppingListChoices initialChoices;
  final VanishedShoppingList? vanished;

  @override
  State<ListSwitcherDemo> createState() => _ListSwitcherDemoState();
}

class _ListSwitcherState extends ChangeNotifier {
  _ListSwitcherState(ShoppingListChoices choices, this._vanished)
    : _lists = choices.lists,
      _openedListId = choices.openedListId;

  List<ShoppingListSummary> _lists;
  String? _openedListId;
  VanishedShoppingList? _vanished;
  var _createdCount = 0;

  ShoppingListChoices get choices =>
      buildShoppingListChoices(_lists, _openedListId);

  VanishedShoppingList? get vanished => _vanished;

  ShoppingListSummary listOf(String id) =>
      _lists.firstWhere((list) => list.id == id);

  void open(String id) {
    _openedListId = id;
    notifyListeners();
  }

  void rename(String id, String name) {
    _lists = [
      for (final list in _lists)
        if (list.id == id) list.copyWith(name: name) else list,
    ];
    notifyListeners();
  }

  void create(String name) {
    _lists = [
      ..._lists,
      ShoppingListSummary(
        id: 'created-list-${_createdCount++}',
        name: name,
        openItemCount: 0,
        itemCount: 0,
        isOwned: true,
        isShared: false,
      ),
    ];
    notifyListeners();
  }

  void acknowledgeVanished() {
    _vanished = null;
    notifyListeners();
  }
}

class _ListSwitcherDemoState extends State<ListSwitcherDemo> {
  late final _state = _ListSwitcherState(
    widget.initialChoices,
    widget.vanished,
  );

  var _isDisposed = false;

  @override
  void dispose() {
    _isDisposed = true;
    _state.dispose();
    super.dispose();
  }

  void _acknowledgeVanished() {
    if (!_isDisposed) {
      _state.acknowledgeVanished();
    }
  }

  Future<void> _rename(BuildContext context, String id) async {
    final name = await showShoppingListNameDialog(
      context,
      kind: ShoppingListNameDialogKind.rename,
      initialName: _state.listOf(id).name,
    );
    if (name != null && mounted) {
      _state.rename(id, name);
    }
  }

  Future<void> _create(BuildContext context) async {
    final name = await showShoppingListNameDialog(
      context,
      kind: ShoppingListNameDialogKind.create,
    );
    if (name != null && mounted) {
      _state.create(name);
    }
  }

  @override
  Widget build(BuildContext context) => SheetPreview(
    builder: (context, close) => ListenableBuilder(
      listenable: _state,
      builder: (context, _) => ShoppingListSwitcherView(
        choices: _state.choices,
        vanished: _state.vanished,
        onOpenList: (id) {
          _state.open(id);
          close(null);
        },
        onRenameList: (id) => unawaited(_rename(context, id)),
        onCreateList: () => unawaited(_create(context)),
        onJoinList: () => close(null),
        ownListLimit: maxOwnListsPerAccount,
        onClosed: _acknowledgeVanished,
      ),
    ),
  );
}
