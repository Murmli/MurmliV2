import 'package:dart_mappable/dart_mappable.dart';

part 'account_restriction.mapper.dart';

/// What explains why the account may not do something right now. Only for
/// display, rights never follow from it.
@MappableEnum()
enum AccountRestriction {
  refundLocked,
  purchaseConfirming,
  withoutSubscription,
  withCredits,
  general,
}
