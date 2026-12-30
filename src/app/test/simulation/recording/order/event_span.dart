/// When the server worked on a request, in ticks that only order the requests
/// of a run. The [end] is when its whole answer had arrived, even if the app
/// learned of it later or never.
class EventSpan {
  const EventSpan(this.begin, this.end);

  final int begin;
  final int end;

  bool endedBefore(EventSpan other) => end < other.begin;

  bool overlaps(EventSpan other) =>
      !endedBefore(other) && !other.endedBefore(this);
}
