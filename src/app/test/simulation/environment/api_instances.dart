/// The instances of the API the sync requests of one device go to in turn.
/// Every other request goes to the first one.
class ApiInstances {
  ApiInstances(this._urls);

  final List<Uri> _urls;
  var _syncRequestCount = 0;

  Uri get first => _urls.first;

  Uri nextForSync() => _urls[_syncRequestCount++ % _urls.length];
}

/// Odd seeds use every instance of the environment, even ones only the first.
List<Uri> apiUrlsOfSeed(int seed, List<Uri> apiUrls) =>
    seed.isOdd ? apiUrls : [apiUrls.first];
