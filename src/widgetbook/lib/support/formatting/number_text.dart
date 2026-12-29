String numberText(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : '$value';
