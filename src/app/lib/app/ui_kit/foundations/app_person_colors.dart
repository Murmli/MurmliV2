import 'package:material_ui/material_ui.dart';

const _darkLetter = Color(0xFF000000);
const _lightLetter = Color(0xFFFFFFFF);

/// The colors of the Okabe-Ito palette, which stay distinguishable with color
/// blindness, each with the letter color of at least 4.5:1 contrast. They are
/// the same in both designs.
enum PersonColor {
  orange(fill: Color(0xFFE69F00), letter: _darkLetter),
  skyBlue(fill: Color(0xFF56B4E9), letter: _darkLetter),
  bluishGreen(fill: Color(0xFF009E73), letter: _darkLetter),
  blue(fill: Color(0xFF0072B2), letter: _lightLetter),
  vermillion(fill: Color(0xFFD55E00), letter: _darkLetter),
  reddishPurple(fill: Color(0xFFCC79A7), letter: _darkLetter);

  const PersonColor({required this.fill, required this.letter});

  final Color fill;
  final Color letter;

  /// The color of the person at [index]; the colors repeat after the last.
  static PersonColor at(int index) => values[index % values.length];
}
