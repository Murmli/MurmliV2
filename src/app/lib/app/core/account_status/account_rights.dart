import 'package:dart_mappable/dart_mappable.dart';

part 'account_rights.mapper.dart';

@MappableClass()
class AccountRights with AccountRightsMappable {
  const AccountRights({
    required this.mayWrite,
    required this.mayShare,
    required this.mayTakeOverOwnership,
  });

  final bool mayWrite;
  final bool mayShare;
  final bool mayTakeOverOwnership;
}
