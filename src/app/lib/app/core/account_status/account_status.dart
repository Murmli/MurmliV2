import 'package:dart_mappable/dart_mappable.dart';

part 'account_status.mapper.dart';

@MappableClass()
class AccountStatus with AccountStatusMappable {
  const AccountStatus({
    required this.mayWrite,
    required this.mayShare,
    required this.mayTakeOverOwnership,
    required this.refundLocked,
    required this.reason,
  });

  final bool mayWrite;
  final bool mayShare;
  final bool mayTakeOverOwnership;

  /// Like [reason] only for display, rights never follow from it.
  final bool refundLocked;

  /// May be one this version does not know.
  final String reason;

  bool get isBasedOnSubscription => reason == 'subscription';
}
