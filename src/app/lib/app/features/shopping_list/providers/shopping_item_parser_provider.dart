import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/mock_shopping_item_parser.dart';
import '../data/shopping_item_parser.dart';

part 'shopping_item_parser_provider.g.dart';

@Riverpod(keepAlive: true)
ShoppingItemParser shoppingItemParser(Ref ref) =>
    const MockShoppingItemParser(delay: Duration(milliseconds: 900));
