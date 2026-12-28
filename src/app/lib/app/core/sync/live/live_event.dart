import 'package:dart_mappable/dart_mappable.dart';

part 'live_event.mapper.dart';

@MappableClass()
sealed class LiveEvent with LiveEventMappable {
  const LiveEvent();
}

@MappableClass()
final class LiveConnected extends LiveEvent with LiveConnectedMappable {
  const LiveConnected();
}

@MappableClass()
final class LiveChanged extends LiveEvent with LiveChangedMappable {
  const LiveChanged();
}

@MappableClass()
final class LiveClosing extends LiveEvent with LiveClosingMappable {
  const LiveClosing({required this.reconnectWindow});

  /// `null` when the server sent no readable window.
  final Duration? reconnectWindow;
}

/// Anything else that arrived, such as a heartbeat or an event this version
/// does not know. It only shows that the connection is alive.
@MappableClass()
final class LiveSignOfLife extends LiveEvent with LiveSignOfLifeMappable {
  const LiveSignOfLife();
}
