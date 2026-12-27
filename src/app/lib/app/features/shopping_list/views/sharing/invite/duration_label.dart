import '../../../../../../i18n/strings.g.dart';

/// Whole minutes, rounded up, and seconds only below one minute.
String durationLabel(Translations translations, Duration duration) {
  final labels = translations.shoppingList.sharing.invite.duration;
  final seconds = (duration.inMilliseconds / 1000).ceil();
  return seconds < 60
      ? labels.seconds(n: seconds)
      : labels.minutes(n: (seconds / 60).ceil());
}
