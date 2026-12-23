import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/crash_reporting/crash_reporting_provider.dart';
import '../../../core/logging/talker_provider.dart';
import '../../../core/sync/sync_core.dart';
import '../app_language.dart';
import 'account_settings_repository.dart';
import 'app_language_provider.dart';

part 'account_settings_sync_provider.g.dart';

/// Keeps the language and the error reports of the device in line with the
/// settings of the account. The preferences of the device stay the source the
/// app reads; this is the only caller of [SelectedAppLanguage.select] and
/// [CrashReporting.setEnabled], and it runs every change one after the other,
/// so a stale change of the account cannot undo a newer one of the user.
@Riverpod(keepAlive: true)
class AccountSettingsSync extends _$AccountSettingsSync {
  Future<void> _operations = Future.value();
  var _refreshQueued = false;

  @override
  void build() {
    ref.listen(firstSyncCompletedProvider, (_, firstSyncCompleted) {
      if (firstSyncCompleted.value ?? false) {
        _scheduleRefresh();
      }
    }, fireImmediately: true);
    final changes = ref
        .watch(accountSettingsRepositoryProvider)
        .watchChanges()
        .listen((_) => _scheduleRefresh());
    ref.onDispose(changes.cancel);
  }

  /// Changes the language of the device and, once the first sync of the
  /// signed-in account has completed, of the account.
  Future<void> setLanguage(AppLanguage language) => _enqueue(() async {
    await _writeToAccountIfReady(
      (repository) => repository.setLanguage(language),
    );
    await ref.read(selectedAppLanguageProvider.notifier).select(language);
  });

  /// Changes the error reports of the device and, once the first sync of the
  /// signed-in account has completed, of the account.
  Future<void> setSendErrorReports(bool sendErrorReports) => _enqueue(() async {
    await _writeToAccountIfReady(
      (repository) => repository.setSendErrorReports(sendErrorReports),
    );
    await ref
        .read(crashReportingProvider.notifier)
        .setEnabled(sendErrorReports);
  });

  Future<void> _writeToAccountIfReady(
    Future<void> Function(AccountSettingsRepository repository) write,
  ) async {
    try {
      await write(ref.read(accountSettingsRepositoryProvider));
    } on SyncNotReadyException {
      return;
    }
  }

  void _scheduleRefresh() {
    if (_refreshQueued) {
      return;
    }
    _refreshQueued = true;
    unawaited(
      _enqueue(() {
        _refreshQueued = false;
        return _refresh();
      }).catchError(
        (Object error, StackTrace stackTrace) =>
            ref.read(talkerProvider).handle(error, stackTrace),
      ),
    );
  }

  Future<void> _refresh() async {
    final SyncedAccountSettings? settings;
    try {
      settings = await ref
          .read(accountSettingsRepositoryProvider)
          .reconcileAndRead(
            deviceLanguage: ref.read(selectedAppLanguageProvider),
            deviceSendsErrorReports: ref
                .read(crashReportingProvider.notifier)
                .storedChoice,
          );
    } on SyncNotReadyException {
      return;
    }
    if (settings == null) {
      return;
    }
    final language = switch (settings.language) {
      final key? => AppLanguage.fromKey(key),
      null => null,
    };
    if (language != null && language != ref.read(selectedAppLanguageProvider)) {
      await ref.read(selectedAppLanguageProvider.notifier).select(language);
    }
    final sendErrorReports = settings.sendErrorReports;
    final crashReporting = ref.read(crashReportingProvider.notifier);
    if (sendErrorReports != null &&
        sendErrorReports != crashReporting.storedChoice) {
      await crashReporting.setEnabled(sendErrorReports);
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _operations.then((_) => operation());
    _operations = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
