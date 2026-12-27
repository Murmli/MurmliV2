import 'dart:convert';
import 'dart:io';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/core/sync/data_types/sync_data_type.dart';
import 'package:app/app/core/sync/data_types/sync_data_types_provider.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../helpers/preferences.dart';
import '../../../../helpers/provider_container.dart';

typedef _Json = Map<String, Object?>;

class _Contract {
  const _Contract({
    required this.wireName,
    required this.scopeId,
    required this.recordId,
    required this.record,
    required this.serverFields,
    required this.updateFields,
    required this.wrongTypes,
    required this.onCreate,
    required this.onUpdate,
    required this.read,
  });

  final String wireName;
  final String scopeId;
  final String recordId;
  final _Json record;
  final Set<String> serverFields;
  final _Json updateFields;
  final _Json wrongTypes;
  final _Json Function(int time) onCreate;
  final _Json Function(int time) onUpdate;
  final Future<_Json> Function(AppDatabase database, String recordId) read;

  _Json get createFields => {
    for (final entry in record.entries)
      if (!serverFields.contains(entry.key)) entry.key: entry.value,
  };
}

final _contracts = <_Contract>[
  _Contract(
    wireName: 'shoppingList',
    scopeId: 'contract-list',
    recordId: 'contract-list',
    record: {'name': 'Contract list'},
    serverFields: const {},
    updateFields: {'name': 'Renamed list'},
    wrongTypes: {'name': 42},
    onCreate: (time) => {},
    onUpdate: (time) => {},
    read: (database, recordId) async {
      final row = await (database.select(
        database.shoppingLists,
      )..where((list) => list.id.equals(recordId))).getSingle();
      return {'name': row.name};
    },
  ),
  _Contract(
    wireName: 'shoppingListItem',
    scopeId: 'contract-scope',
    recordId: 'contract-item',
    record: {
      'name': 'Contract item',
      'quantity': 2.5,
      'unit': 'gram',
      'category': 'frozen',
      'checked': true,
      'language': 'fr',
      'createdAt': 1000,
      'changedAt': 2000,
      'changedBy': 'contract-member',
    },
    serverFields: const {'createdAt', 'changedAt', 'changedBy'},
    updateFields: {
      'name': 'Renamed item',
      'quantity': 4.25,
      'unit': 'liter',
      'category': 'dairy',
      'checked': false,
    },
    wrongTypes: {
      'name': 42,
      'quantity': 'x',
      'unit': 42,
      'category': 42,
      'checked': 'yes',
      'language': 42,
    },
    onCreate: (time) => {
      'createdAt': time,
      'changedAt': time,
      'changedBy': null,
    },
    onUpdate: (time) => {'changedAt': time, 'changedBy': null},
    read: (database, recordId) async {
      final row = await (database.select(
        database.shoppingListItems,
      )..where((item) => item.id.equals(recordId))).getSingle();
      return {
        'name': row.name,
        'quantity': row.quantity,
        'unit': row.unit,
        'category': row.category,
        'checked': row.checked,
        'language': row.language,
        'createdAt': row.createdAt,
        'changedAt': row.changedAt,
        'changedBy': row.changedBy,
      };
    },
  ),
  _Contract(
    wireName: 'shoppingCategoryOrder',
    scopeId: 'contract-personal',
    recordId: 'contract-personal',
    record: {
      'categories': ['frozen', 'dairy'],
    },
    serverFields: const {},
    updateFields: {
      'categories': ['fruits'],
    },
    wrongTypes: {'categories': 'dairy'},
    onCreate: (time) => {},
    onUpdate: (time) => {},
    read: (database, recordId) async {
      final row = await (database.select(
        database.shoppingCategoryOrders,
      )..where((order) => order.scopeId.equals(recordId))).getSingle();
      return {'categories': row.categories};
    },
  ),
];

List<_Json> _objectsOf(Object? entries) => [
  for (final entry in entries as List<Object?>? ?? const []) entry! as _Json,
];

List<_Json> _readShoppingCases() {
  final root = Directory('../sync-cases/shopping');
  final files = [
    for (final entity in root.listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.json') &&
          entity.parent.absolute.path != root.absolute.path)
        entity,
  ]..sort((first, second) => first.path.compareTo(second.path));
  expect(files, isNotEmpty, reason: 'no shopping sync case found');
  return [
    for (final file in files) jsonDecode(file.readAsStringSync()) as _Json,
  ];
}

List<_Json> _commandsOf(_Json syncCase) => [
  ..._objectsOf(syncCase['given']),
  ..._objectsOf(syncCase['race']),
];

List<_Json> _expectedRecordsOf(_Json syncCase) => [
  ..._objectsOf((syncCase['expect']! as _Json)['records']),
  for (final byOrder
      in (syncCase['expectByOrder'] as _Json? ?? const {}).values)
    ..._objectsOf((byOrder! as _Json)['records']),
];

void main() {
  late AppDatabase database;
  late Map<String, SyncDataType> registered;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    final container = createContainer(await createPreferences({}));
    registered = {
      for (final dataType in container.read(syncDataTypesProvider))
        dataType.name: dataType,
    };
  });

  SyncDataType registeredFor(String wireName, {required String reason}) {
    expect(registered, contains(wireName), reason: reason);
    return registered[wireName]!;
  }

  group('shopping sync cases', () {
    test('every data type the cases name is registered', () {
      for (final syncCase in _readShoppingCases()) {
        final caseId = syncCase['id'];
        final names = {
          for (final name in syncCase['dataTypes']! as List<Object?>)
            name! as String,
          for (final command in _commandsOf(syncCase))
            command['dataType']! as String,
          for (final record in _expectedRecordsOf(syncCase))
            record['dataType']! as String,
        };
        for (final name in names) {
          registeredFor(name, reason: '$caseId names $name');
        }
      }
    });

    test('every command of the shopping sync cases passes the limits of the '
        'registered data type', () {
      for (final syncCase in _readShoppingCases()) {
        for (final command in _commandsOf(syncCase)) {
          final kind = SyncCommandKind.values.byName(
            command['kind']! as String,
          );
          if (kind == SyncCommandKind.delete) {
            continue;
          }
          final dataTypeName = command['dataType']! as String;
          final dataType = registeredFor(
            dataTypeName,
            reason: '${syncCase['id']} names $dataTypeName',
          );

          expect(
            () => dataType.checkLimits(kind, command['fields']! as _Json),
            returnsNormally,
            reason: '${syncCase['id']}: ${kind.name} of $dataTypeName',
          );
        }
      }
    });

    test('every field of the expected records of the shopping sync cases is '
        'stored by the registered data type', () async {
      for (final syncCase in _readShoppingCases()) {
        final caseId = syncCase['id'];
        final commands = _commandsOf(syncCase);
        for (final expected in _expectedRecordsOf(syncCase)) {
          final dataTypeName = expected['dataType']! as String;
          final recordId = expected['record']! as String;
          final dataType = registeredFor(
            dataTypeName,
            reason: '$caseId expects $dataTypeName',
          );
          final contract = _contracts.singleWhere(
            (contract) => contract.wireName == dataTypeName,
          );
          final command = commands.firstWhere(
            (command) =>
                command['dataType'] == dataTypeName &&
                command['record'] == recordId,
            orElse: () => fail('$caseId has no command for $recordId'),
          );
          final caseFields = expected['fields']! as _Json;

          await dataType.writeServerRecord(
            database,
            scopeId: command['scope']! as String,
            recordId: recordId,
            fields: {...contract.record, ...caseFields},
          );
          final stored = await contract.read(database, recordId);

          for (final entry in caseFields.entries) {
            expect(
              stored,
              contains(entry.key),
              reason: '$caseId: ${entry.key} is no contract field',
            );
            expect(
              stored[entry.key],
              entry.value,
              reason: '$caseId: ${entry.key} of $recordId is not stored',
            );
          }
        }
      }
    });
  });

  for (final contract in _contracts) {
    group(contract.wireName, () {
      Future<void> writeContractRecord() =>
          registered[contract.wireName]!.writeServerRecord(
            database,
            scopeId: contract.scopeId,
            recordId: contract.recordId,
            fields: contract.record,
          );

      test('writeServerRecord with every contract field stores every '
          'value', () async {
        await writeContractRecord();

        expect(
          await contract.read(database, contract.recordId),
          contract.record,
        );
      });

      test('createRecordIfMissing with every create field stores every '
          'value', () async {
        await registered[contract.wireName]!.createRecordIfMissing(
          database,
          scopeId: contract.scopeId,
          recordId: contract.recordId,
          fields: contract.createFields,
          time: 3000,
        );

        expect(await contract.read(database, contract.recordId), {
          ...contract.createFields,
          ...contract.onCreate(3000),
        });
      });

      test('updateRecordIfPresent with every updatable field stores every '
          'value', () async {
        await writeContractRecord();

        await registered[contract.wireName]!.updateRecordIfPresent(
          database,
          scopeId: contract.scopeId,
          recordId: contract.recordId,
          fields: contract.updateFields,
          time: 4000,
        );

        expect(await contract.read(database, contract.recordId), {
          ...contract.record,
          ...contract.updateFields,
          ...contract.onUpdate(4000),
        });
      });

      test('checkLimits names each create field whose value has the wrong '
          'type', () {
        final dataType = registered[contract.wireName]!;
        dataType.checkLimits(SyncCommandKind.create, contract.createFields);

        expect(
          contract.wrongTypes.keys,
          unorderedEquals(contract.createFields.keys),
        );
        for (final entry in contract.wrongTypes.entries) {
          expect(
            () => dataType.checkLimits(SyncCommandKind.create, {
              ...contract.createFields,
              entry.key: entry.value,
            }),
            throwsA(
              isA<SyncLimitExceededException>()
                  .having(
                    (error) => error.dataType,
                    'dataType',
                    contract.wireName,
                  )
                  .having((error) => error.field, 'field', entry.key),
            ),
            reason: 'the wrong type of ${entry.key}',
          );
        }
      });
    });
  }
}
