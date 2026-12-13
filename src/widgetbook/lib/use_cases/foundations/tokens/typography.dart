import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_typography.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _sampleSentence =
    'Zwölf Boxkämpfer jagen Viktor quer über den großen Sylter Deich – '
    'ÄÖÜ 0123456789 · 1,5 l';

const _rows = <({String name, TextStyle style, List<String> roles})>[
  (name: 'display', style: AppTypography.display, roles: ['displaySmall']),
  (name: 'hero', style: AppTypography.hero, roles: ['displayMedium']),
  (name: 'brand', style: AppTypography.brand, roles: []),
  (name: 'wordmark', style: AppTypography.wordmark, roles: []),
  (
    name: 'title',
    style: AppTypography.title,
    roles: ['headlineSmall', 'titleLarge'],
  ),
  (name: 'dialogTitle', style: AppTypography.dialogTitle, roles: []),
  (name: 'heading', style: AppTypography.heading, roles: ['titleMedium']),
  (name: 'bodyLarge', style: AppTypography.bodyLarge, roles: ['bodyLarge']),
  (name: 'button', style: AppTypography.button, roles: []),
  (name: 'body', style: AppTypography.body, roles: ['bodyMedium']),
  (
    name: 'label',
    style: AppTypography.label,
    roles: ['titleSmall', 'labelLarge', 'labelMedium'],
  ),
  (
    name: 'smallLabel',
    style: AppTypography.smallLabel,
    roles: ['labelSmall', 'bodySmall (weight 500)'],
  ),
  (name: 'rowTitle', style: AppTypography.rowTitle, roles: []),
  (name: 'sectionTitle', style: AppTypography.sectionTitle, roles: []),
  (name: 'rowDetail', style: AppTypography.rowDetail, roles: []),
];

@widgetbook.UseCase(
  name: 'Text styles',
  type: AppTypography,
  path: '[Foundations]/Tokens',
)
Widget textStyles(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Text styles',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, row) in _rows.indexed) ...[
            if (index > 0) const SizedBox(height: AppSpacing.space12),
            _TextStyleRow(name: row.name, style: row.style, roles: row.roles),
          ],
        ],
      ),
    ),
  ],
);

class _TextStyleRow extends StatelessWidget {
  const _TextStyleRow({
    required this.name,
    required this.style,
    required this.roles,
  });

  final String name;
  final TextStyle style;
  final List<String> roles;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final fontSize = style.fontSize!;
    final lineHeight = (fontSize * style.height!).round();
    final details = [
      style.fontFamily!,
      '${_number(fontSize)} / $lineHeight px',
      'weight ${style.fontWeight!.value}',
      if (style.letterSpacing != null)
        'letter spacing ${_number(style.letterSpacing!)}',
      if (roles.isNotEmpty) 'TextTheme: ${roles.join(', ')}',
    ];
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_sampleSentence, style: style.copyWith(color: colors.ink)),
          const SizedBox(height: AppSpacing.space4),
          Text(name, style: textTheme.labelMedium),
          Text(
            details.join(' · '),
            style: textTheme.bodySmall?.copyWith(color: colors.inkSecondary),
          ),
        ],
      ),
    );
  }

  String _number(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}
