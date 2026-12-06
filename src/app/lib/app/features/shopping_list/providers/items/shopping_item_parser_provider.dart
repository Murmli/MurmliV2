import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../data/parser/mock_shopping_item_parser.dart';
import '../../data/parser/shopping_item_parser.dart';

part 'shopping_item_parser_provider.g.dart';

@Riverpod(keepAlive: true)
ShoppingItemParser shoppingItemParser(Ref ref) =>
    const MockShoppingItemParser(delay: Duration(milliseconds: 900));
