import 'dart:async';
import 'dart:collection';

import '../device/device_incarnation.dart';

/// The one secure storage of the process, which reads and writes the entries
/// of the device whose zone accesses it.
class RoutedSecureStorage extends MapBase<String, String> {
  @override
  String? operator [](Object? key) => _entries[key];

  @override
  void operator []=(String key, String value) => _entries[key] = value;

  @override
  Iterable<String> get keys => _entries.keys;

  @override
  String? remove(Object? key) => _entries.remove(key);

  @override
  void clear() => _entries.clear();

  Map<String, String> get _entries => switch (Zone.current[#incarnation]) {
    final DeviceIncarnation incarnation => incarnation.device.secureEntries,
    _ => throw StateError('Secure storage was used outside a simulated device'),
  };
}
