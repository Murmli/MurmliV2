import 'package:dart_mappable/dart_mappable.dart';

part 'credit_action_kind.mapper.dart';

/// The names are the identifiers of the server.
@MappableEnum()
enum CreditActionKind {
  refineShoppingListItem,

  /// An identifier this version does not know.
  unknown;

  static CreditActionKind of(String identifier) =>
      values.asNameMap()[identifier] ?? unknown;
}
