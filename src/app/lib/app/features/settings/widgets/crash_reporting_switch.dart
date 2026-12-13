import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../core/crash_reporting/crash_reporting_provider.dart';
import '../../../ui_kit/components/lists/switch_entry.dart';
import '../../../ui_kit/foundations/app_symbols.dart';
import '../providers/account_settings_sync_provider.dart';

enum CrashReportingSwitchVariant { described, compact }

class CrashReportingSwitch extends ConsumerWidget {
  const CrashReportingSwitch({
    this.variant = CrashReportingSwitchVariant.described,
    super.key,
  });

  final CrashReportingSwitchVariant variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t.settings.crashReporting;
    final isEnabled = ref.watch(crashReportingProvider);
    void setEnabled(bool shouldSend) => unawaited(
      ref
          .read(accountSettingsSyncProvider.notifier)
          .setSendErrorReports(shouldSend),
    );
    return switch (variant) {
      CrashReportingSwitchVariant.described => SwitchEntry(
        icon: Symbols.bug_report_rounded,
        title: translations.send,
        subtitle: translations.description,
        value: isEnabled,
        onChanged: setEnabled,
      ),
      CrashReportingSwitchVariant.compact => SwitchListTile(
        contentPadding: EdgeInsetsDirectional.zero,
        title: Text(translations.send, style: TextTheme.of(context).bodyLarge),
        value: isEnabled,
        onChanged: setEnabled,
      ),
    };
  }
}
