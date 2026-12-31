import 'package:dart_mappable/dart_mappable.dart';

import 'credits.dart';

part 'credit_snapshot.mapper.dart';

@MappableClass()
class CreditSnapshot with CreditSnapshotMappable {
  const CreditSnapshot({required this.credits, required this.fetchedAt});

  final Credits credits;

  /// By the clock of the device.
  final DateTime fetchedAt;
}
