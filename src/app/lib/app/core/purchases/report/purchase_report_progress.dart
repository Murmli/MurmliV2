import 'package:dart_mappable/dart_mappable.dart';

part 'purchase_report_progress.mapper.dart';

/// Whether a purchase still waits for the backend to confirm it.
@MappableEnum()
enum PurchaseReportProgress { none, waiting, takesLonger }
