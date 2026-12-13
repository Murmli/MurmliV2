import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _framed(InlineNotice notice) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: Align(alignment: AlignmentDirectional.topCenter, child: notice),
);

@widgetbook.UseCase(
  name: 'Success',
  type: InlineNotice,
  path: '[Components]/Notices',
)
Widget successInlineNotice(BuildContext context) => _framed(
  InlineNotice(
    icon: Symbols.check_circle_rounded,
    title: context.t.shoppingList.allChecked.title,
    message: context.t.shoppingList.allChecked.hint,
  ),
);

@widgetbook.UseCase(
  name: 'With action',
  type: InlineNotice,
  path: '[Components]/Notices',
)
Widget withActionInlineNotice(BuildContext context) => _framed(
  InlineNotice(
    icon: Symbols.check_circle_rounded,
    title: context.t.shoppingList.allChecked.title,
    message: context.t.shoppingList.allChecked.hint,
    actionLabel: context.t.shoppingList.allChecked.removeChecked,
    onAction: () {},
  ),
);

@widgetbook.UseCase(
  name: 'Info',
  type: InlineNotice,
  path: '[Components]/Notices',
)
Widget infoInlineNotice(BuildContext context) => _framed(
  InlineNotice(
    icon: Symbols.info_rounded,
    title: context.knobs.string(
      label: 'Title',
      initialValue: context.t.shoppingList.lists.unavailable(
        name: sampleListName,
      ),
    ),
    tone: InlineNoticeTone.info,
    isLiveRegion: true,
  ),
);

@widgetbook.UseCase(
  name: 'Long text',
  type: InlineNotice,
  path: '[Components]/Notices',
)
Widget longTextInlineNotice(BuildContext context) => _framed(
  InlineNotice(
    icon: Symbols.check_circle_rounded,
    title: context.knobs.string(
      label: 'Title',
      initialValue: context.t.shoppingList.empty.hint,
    ),
    message: context.knobs.string(
      label: 'Message',
      initialValue: context.t.onboarding.subline,
    ),
  ),
);
