const sampleListName = 'Grillabend bei Anna';

final nearLimitSampleListName = List.filled(
  8,
  'Wocheneinkauf',
).join(' ').substring(0, 97);

String longSampleListNameOf(String seed) =>
    List.filled(100, seed).join(' ').substring(0, 100);

final longSampleListName = longSampleListNameOf('Gartenfest');
