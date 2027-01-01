import 'package:dart_mappable/dart_mappable.dart';

part 'subscription_store.mapper.dart';

@MappableEnum()
enum SubscriptionStore { appStore, googlePlay, other }
