import 'package:dart_mappable/dart_mappable.dart';

part 'purchase_report_progress.mapper.dart';

@MappableEnum()
enum PurchaseReportProgress { none, waiting, takesLonger }
