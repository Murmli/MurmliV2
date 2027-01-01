import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'account_restriction_open_provider.g.dart';

/// Whether the hint about a missing right is open, so that a second attempt
/// opens no other one above it.
@Riverpod(keepAlive: true)
class AccountRestrictionOpen extends _$AccountRestrictionOpen {
  @override
  bool build() => false;

  void set({required bool isOpen}) => state = isOpen;
}
