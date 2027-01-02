import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'purchase_report_random_provider.g.dart';

@Riverpod(keepAlive: true)
Random purchaseReportRandom(Ref ref) => Random();
