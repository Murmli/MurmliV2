import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'purchases_gateway.dart';

part 'purchases_gateway_provider.g.dart';

@Riverpod(keepAlive: true)
PurchasesGateway purchasesGateway(Ref ref) => const PurchasesGateway();
