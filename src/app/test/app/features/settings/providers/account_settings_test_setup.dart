import 'dart:convert';

import '../../../core/sync/sync_test_setup.dart';

Map<String, Object?> accountSettingsRecord({
  String? language,
  bool? sendErrorReports,
}) => {
  'dataType': 'accountSettings',
  'id': personalScopeId,
  'fields': {'language': language, 'sendErrorReports': sendErrorReports},
};

Future<List<List<Object?>>> queuedCommands(SyncTestHarness harness) async => [
  for (final command in await harness.readCommands())
    [command.kind, jsonDecode(command.fields!)],
];
