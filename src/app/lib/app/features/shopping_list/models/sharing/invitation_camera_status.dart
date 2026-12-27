import 'package:dart_mappable/dart_mappable.dart';

part 'invitation_camera_status.mapper.dart';

@MappableEnum()
enum InvitationCameraStatus {
  starting,
  running,
  permissionDenied,
  unavailable,
  failed,
}
