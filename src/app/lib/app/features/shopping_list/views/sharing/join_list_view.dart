import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/navigation/subpage_header.dart';
import '../../../../ui_kit/components/status_message.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/sharing/join_list_state.dart';
import 'join_list_failure_text.dart';

const _progressIndicatorSize = 24.0;

class JoinListView extends StatelessWidget {
  const JoinListView({
    required this.state,
    required this.onJoin,
    required this.onRetry,
    required this.onClose,
    super.key,
  });

  final JoinListState state;
  final VoidCallback onJoin;
  final VoidCallback onRetry;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.join;
    final closeButton = TextButton(
      onPressed: onClose,
      child: Text(translations.close),
    );
    return Scaffold(
      backgroundColor: context.colors.background,
      body: Column(
        children: [
          SubpageHeader(
            title: translations.title,
            backTooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onBack: onClose,
          ),
          Expanded(
            child: switch (state) {
              JoinListLoading() => _Progress(label: translations.loading),
              JoinListPreview(
                :final listName,
                :final ownerName,
                :final isJoining,
              ) =>
                _Status(
                  icon: Symbols.group_add_rounded,
                  title: listName.isEmpty
                      ? translations.invitationWithoutName(owner: ownerName)
                      : translations.invitation(
                          owner: ownerName,
                          list: listName,
                        ),
                  hint: translations.invitationHint,
                  actions: [
                    FilledButton(
                      onPressed: isJoining ? null : onJoin,
                      child: isJoining
                          ? SizedBox.square(
                              dimension: _progressIndicatorSize,
                              child: CircularProgressIndicator(
                                semanticsLabel: translations.joining,
                              ),
                            )
                          : Text(translations.confirm),
                    ),
                    TextButton(
                      onPressed: onClose,
                      child: Text(translations.cancel),
                    ),
                  ],
                ),
              JoinListJoined(isListDelayed: false) ||
              JoinListOpened() => _Progress(label: translations.joined.loading),
              JoinListJoined() => _Status(
                icon: Symbols.check_circle_rounded,
                title: translations.joined.title,
                hint: translations.joined.delayed,
                actions: [closeButton],
              ),
              final JoinListFailed failure => _Failure(
                failure: failure,
                onRetry: onRetry,
                closeButton: closeButton,
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.space16,
        children: [
          const CircularProgressIndicator(),
          Semantics(
            liveRegion: true,
            child: Text(label, textAlign: TextAlign.center),
          ),
        ],
      ),
    ),
  );
}

class _Status extends StatelessWidget {
  const _Status({
    required this.icon,
    required this.title,
    required this.hint,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final String hint;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              liveRegion: true,
              child: StatusMessage(icon: icon, title: title, hint: hint),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.space8,
            children: actions,
          ),
        ),
      ],
    ),
  );
}

class _Failure extends StatelessWidget {
  const _Failure({
    required this.failure,
    required this.onRetry,
    required this.closeButton,
  });

  final JoinListFailed failure;
  final VoidCallback onRetry;
  final Widget closeButton;

  @override
  Widget build(BuildContext context) {
    final text = joinListFailureText(context.t, failure);
    return _Status(
      icon: failure.reason == JoinListFailureReason.unanswered
          ? Symbols.cloud_off_rounded
          : Symbols.error_rounded,
      title: text.title,
      hint: text.hint,
      actions: [
        if (failure.reason.isRetryable)
          FilledButton(
            onPressed: onRetry,
            child: Text(context.t.shoppingList.sharing.join.retry),
          ),
        closeButton,
      ],
    );
  }
}
