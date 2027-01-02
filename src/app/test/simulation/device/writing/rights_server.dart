import 'dart:convert';

import '../../../helpers/authentication.dart';
import '../../checks/recorded_exchanges.dart';
import '../../environment/loopback_guard.dart';
import '../../recording/account_access/account_access_history.dart';
import '../../simulated_device_setup.dart';
import '../simulated_device.dart';

/// Answers one device that owns the list [listId]. It sends its full state to a
/// request without a token or with commands, otherwise only the personal scope,
/// since a record it sends counts as changed. Like the server it rejects every command while [mayWrite] is false,
/// except the deletion of a list.
class RightsServer {
  static const listId = 'list';

  var mayWrite = true;
  final _decisions = <Object?, Json>{};
  var _hasList = true;

  /// By data type and id of the record.
  final _records = <(String, String), Json>{
    ('shoppingList', listId): {'name': 'Einkauf'},
  };

  void putItem(String itemId, {bool checked = false}) =>
      _records[('shoppingListItem', itemId)] = {
        ..._itemDefaults,
        'name': itemId,
        'checked': checked,
      };

  void putSettings({String? language, bool? sendErrorReports}) =>
      _records[('accountSettings', personalScopeId)] = {
        'language': language,
        'sendErrorReports': sendErrorReports,
      };

  static const _itemDefaults = {
    'category': 'miscellaneous',
    'checked': false,
    'aiPending': false,
    'language': 'de',
    'createdAt': 1000,
    'changedAt': 1000,
  };

  Future<SimulatedDevice> bootDeviceWith(LoopbackGuard guard) async {
    final api = await serveOnLoopback(
      (path, body) =>
          path == '/v1/sync' ? _process(body) : jsonEncode({'id': accountId}),
    );
    final device = await bootDevice(guard: guard, apiUrls: [addressOf(api)]);
    await device.signIn(signInEmail);
    await device.synchronize();
    return device;
  }

  String _process(String body) {
    final request = jsonDecode(body) as Json;
    final commands = (request['commands']! as List<Object?>).cast<Json>();
    final results = [for (final command in commands) _resultOf(command)];
    final sendsList = request['token'] == null || commands.isNotEmpty;
    return jsonEncode({
      ...jsonDecode(syncResponseWith(results)) as Json,
      'coversAllScopes': sendsList,
      'scopes': [
        personalBlock(
          records: _recordsOf({'accountSettings', 'testNote'}),
          access: mayWrite ? fullAccountAccess : withoutWriting,
          fullState: true,
        ),
        if (_hasList && sendsList)
          listBlock(
            listId,
            records: _recordsOf({'shoppingList', 'shoppingListItem'}),
            fullState: true,
          ),
      ],
    });
  }

  Json _resultOf(Json command) {
    if (_decisions[command['id']] case final decision?) {
      return {
        'commandId': command['id'],
        'status': 'alreadyProcessed',
        'original': decision,
      };
    }
    final isListDeletion =
        command['kind'] == 'delete' && command['dataType'] == 'shoppingList';
    final isApplied = mayWrite || isListDeletion;
    if (isApplied) {
      _apply(command);
    }
    final decision = _decisions[command['id']] = isApplied
        ? {'status': 'applied'}
        : {'status': 'rejected', 'reason': 'accountMayNotWrite'};
    return {'commandId': command['id'], ...decision};
  }

  void _apply(Json command) {
    final dataType = command['dataType']! as String;
    final key = (dataType, command['recordId']! as String);
    if (command['kind'] != 'delete') {
      _records[key] = {
        if (dataType == 'shoppingListItem') ..._itemDefaults,
        if (dataType == 'testNote') 'pinned': false,
        ...?_records[key],
        ...command['fields']! as Json,
      };
      return;
    }
    _records.remove(key);
    if (dataType == 'shoppingList') {
      _hasList = false;
    }
  }

  List<Json> _recordsOf(Set<String> dataTypes) => [
    for (final MapEntry(key: (dataType, id), value: fields) in _records.entries)
      if (dataTypes.contains(dataType))
        {'dataType': dataType, 'id': id, 'fields': fields},
  ];
}
