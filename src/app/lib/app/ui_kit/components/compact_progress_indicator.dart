import 'package:material_ui/material_ui.dart';

enum CompactProgressIndicatorSize {
  small(16),
  medium(20),
  large(24);

  const CompactProgressIndicatorSize(this.dimension);

  final double dimension;
}

class CompactProgressIndicator extends StatelessWidget {
  const CompactProgressIndicator({
    required this.size,
    this.semanticsLabel,
    super.key,
  });

  final CompactProgressIndicatorSize size;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size.dimension,
    child: CircularProgressIndicator(semanticsLabel: semanticsLabel),
  );
}
