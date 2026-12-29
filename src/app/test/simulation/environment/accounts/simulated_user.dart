import 'package:app/app/core/identifiers/new_uuid.dart';

/// A person of a run, who keeps the name and the devices for the whole run, but
/// gets another account after the deletion of the one before.
class SimulatedUser {
  SimulatedUser(this.name);

  final String name;

  // Every account is new, because the database of the environment outlives runs.
  var _email = _newEmail();

  static String _newEmail() => 'simulation-${newUuid()}@example.test';

  String get email => _email;

  /// What the server knows the account by.
  String get subject => _email.split('@').first;

  void replaceAccount() => _email = _newEmail();
}
