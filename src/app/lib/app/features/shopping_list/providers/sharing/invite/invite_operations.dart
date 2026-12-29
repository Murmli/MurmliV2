import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:talker/talker.dart';

import '../../../../../core/concurrency/serial_queue.dart';
import '../../../../../core/crash_reporting/crash_reporter.dart';
import '../../../../../core/crash_reporting/crash_reporter_provider.dart';
import '../../../../../core/logging/talker_provider.dart';
import '../../../models/sharing/invite/invite_failure.dart';

/// Runs the operations of inviting to a list one after the other, for as long
/// as [isCurrent].
class InviteOperations {
  InviteOperations(Ref ref, this.isCurrent, this.onFailed)
    : _talker = ref.read(talkerProvider),
      _crashReporter = ref.read(crashReporterProvider);

  final bool Function() isCurrent;
  final void Function(InviteFailure failure) onFailed;
  final Talker _talker;
  final CrashReporter _crashReporter;
  final _operations = SerialQueue();

  void enqueue(Future<void> Function() operation) => unawaited(
    _operations.add(() async {
      if (isCurrent()) {
        await operation();
      }
    }),
  );

  /// Ends only [step] when [run] throws, and reports the error.
  Future<void> guard(InviteStep step, Future<void> Function() run) async {
    try {
      await run();
    } on Object catch (error, stackTrace) {
      // The text of the error could contain the invitation link.
      _talker.error(
        'Inviting to a list failed at ${step.name}: ${error.runtimeType}',
        null,
        stackTrace,
      );
      _crashReporter
          .reportProblem('A step of inviting to a list failed unexpectedly')
          .ignore();
      if (isCurrent()) {
        onFailed(InviteFailure(step, InviteFailureReason.failed));
      }
    }
  }
}
