import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';

CleanupPreview sampleCleanupPreview({
  required int count,
  List<String> names = const [],
}) => CleanupPreview(
  listId: 'sample-list',
  itemIds: [for (var index = 0; index < count; index++) 'sample-item-$index'],
  names: names,
);
