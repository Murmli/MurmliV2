String formatQuantity(double quantity, {required String decimalSeparator}) =>
    quantity
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'\.?0+$'), '')
        .replaceFirst('.', decimalSeparator);
