import 'package:dart_mappable/dart_mappable.dart';

part 'restricted_action.mapper.dart';

@MappableEnum()
enum RestrictedAction { write, share, takeOverOwnership }
