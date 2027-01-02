import 'package:dart_mappable/dart_mappable.dart';

part 'subscription_deletion_notice_kind.mapper.dart';

@MappableEnum()
enum SubscriptionDeletionNoticeKind {
  appStoreOnThisDevice,
  appStoreElsewhere,
  googlePlayOnThisDevice,
  googlePlayElsewhere,
  bothWithAppStoreOnThisDevice,
  bothWithGooglePlayOnThisDevice,
  undetermined,
}
