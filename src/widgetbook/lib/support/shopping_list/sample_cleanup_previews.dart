import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';
import 'package:app/app/features/shopping_list/models/screen/cleanup_scope.dart';

CleanupPreview sampleCleanupPreview(
  CleanupScope scope, {
  required List<String> names,
  int? count,
}) => CleanupPreview(
  listId: 'sample-list',
  scope: scope,
  itemIds: [
    for (var index = 0; index < (count ?? names.length); index++)
      'sample-item-$index',
  ],
  names: names,
);

const sampleCheckedNames = ['Haferflocken', 'Bananen', 'Olivenöl'];
