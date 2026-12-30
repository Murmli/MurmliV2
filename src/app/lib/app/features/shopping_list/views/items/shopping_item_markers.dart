import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/record_markers.dart';
import '../../models/items/shopping_item.dart';

Set<RecordMarker> shoppingItemMarkers(
  ShoppingItem item, {
  required bool isWaitingToSync,
}) => {
  if (isWaitingToSync) RecordMarker.onlyOnDevice,
  if (item.aiPending) RecordMarker.awaitingAi,
};

String recordMarkerLabel(Translations translations, RecordMarker marker) {
  final texts = translations.recordMarkers;
  return switch (marker) {
    RecordMarker.onlyOnDevice => texts.onlyOnDevice.label,
    RecordMarker.awaitingAi => texts.awaitingAi.label,
  };
}

/// What happens next. The AI skips a checked item until it is open again.
String recordMarkerHint(
  Translations translations,
  RecordMarker marker, {
  required bool isChecked,
}) {
  final texts = translations.recordMarkers;
  return switch (marker) {
    RecordMarker.onlyOnDevice => texts.onlyOnDevice.hint,
    RecordMarker.awaitingAi when isChecked => texts.awaitingAi.checkedHint,
    RecordMarker.awaitingAi => texts.awaitingAi.hint,
  };
}
