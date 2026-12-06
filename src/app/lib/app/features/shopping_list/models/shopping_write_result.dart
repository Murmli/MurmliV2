import 'package:dart_mappable/dart_mappable.dart';

part 'shopping_write_result.mapper.dart';

@MappableClass()
sealed class ShoppingWriteResult with ShoppingWriteResultMappable {
  const ShoppingWriteResult();

  const factory ShoppingWriteResult.written() = ShoppingWritten;

  const factory ShoppingWriteResult.notReady() = ShoppingNotReady;

  const factory ShoppingWriteResult.listUnavailable() = ShoppingListUnavailable;
}

@MappableClass()
final class ShoppingWritten extends ShoppingWriteResult
    with ShoppingWrittenMappable {
  const ShoppingWritten();
}

@MappableClass()
final class ShoppingNotReady extends ShoppingWriteResult
    with ShoppingNotReadyMappable {
  const ShoppingNotReady();
}

@MappableClass()
final class ShoppingListUnavailable extends ShoppingWriteResult
    with ShoppingListUnavailableMappable {
  const ShoppingListUnavailable();
}
