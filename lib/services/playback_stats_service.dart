import 'package:hive/hive.dart';
import 'package:jel_music/hive/classes/songs.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/helpers/stats_aggregations.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/services/playback_stats_source.dart';

class StatsUnsupportedException implements Exception {}

Future<Map<String, ModelSongs>> defaultSongCatalogLoader() async {
  final box = await Hive.openBox<Songs>('songs');
  final mapper = Mappers();
  final catalog = <String, ModelSongs>{};
  for (final song in box.values) {
    final model = mapper.convertHiveSongToModelSong(song);
    final id = model.id;
    if (id != null && id.isNotEmpty) {
      catalog[id] = model;
    }
  }
  return catalog;
}

class _CacheEntry<T> {
  final T value;
  final DateTime expiresAt;

  const _CacheEntry({required this.value, required this.expiresAt});

  bool isExpired(DateTime now) => !expiresAt.isAfter(now);
}

class PlaybackStatsService {
  final PlaybackStatsSource source;
  final Future<Map<String, ModelSongs>> Function() _songCatalogLoader;
  final Duration cacheTtl;
  final DateTime Function() _clock;

  late final String _sourceKey =
      '${source.runtimeType}#${identityHashCode(source)}';
  late final Mappers _mappers = Mappers();

  final Map<String, _CacheEntry<dynamic>> _cache = {};
  final Map<String, Future<dynamic>> _inFlight = {};
  final Map<String, int> _generations = {};

  PlaybackStatsService({
    required this.source,
    Future<Map<String, ModelSongs>> Function()? songCatalogLoader,
    this.cacheTtl = const Duration(minutes: 5),
    DateTime Function()? clock,
  }) : _songCatalogLoader = songCatalogLoader ?? defaultSongCatalogLoader,
       _clock = clock ?? DateTime.now;

  bool get supportsArtists => source.supportsArtists;

  Future<StatsDailyBundle> loadDaily(
    StatsRange range, {
    bool forceRefresh = false,
  }) {
    final now = _clock();
    final key = _rangeKey('daily', range, now);
    if (forceRefresh) _invalidateCatalog();
    return _cached<StatsDailyBundle>(
      key: key,
      loader: () => _fetchDaily(range, now),
      forceRefresh: forceRefresh,
    );
  }

  Future<List<StatsArtistRow>> loadArtists(
    StatsRange range, {
    bool forceRefresh = false,
  }) async {
    if (!supportsArtists) throw StatsUnsupportedException();
    final now = _clock();
    final key = _rangeKey('artists', range, now);
    if (forceRefresh) _invalidateCatalog();
    return _cached<List<StatsArtistRow>>(
      key: key,
      loader: () => _fetchArtists(range, now),
      forceRefresh: forceRefresh,
    );
  }

  Future<List<StatsSongRow>> loadSongs(
    StatsRange range, {
    bool forceRefresh = false,
  }) {
    final now = _clock();
    final key = _rangeKey('songs', range, now);
    if (forceRefresh) _invalidateCatalog();
    return _cached<List<StatsSongRow>>(
      key: key,
      loader: () => _fetchSongs(range, now),
      forceRefresh: forceRefresh,
    );
  }

  Future<List<StatsDayEvent>> loadDay(
    DateTime day, {
    bool forceRefresh = false,
  }) {
    final normalized = DateTime(day.year, day.month, day.day);
    final key = _dayKey(normalized);
    if (forceRefresh) _invalidateCatalog();
    return _cached<List<StatsDayEvent>>(
      key: key,
      loader: () => _fetchDay(normalized),
      forceRefresh: forceRefresh,
    );
  }

  Future<List<StatsSongRow>> loadAllTimeSongs({bool forceRefresh = false}) {
    return loadSongs(StatsRange.all, forceRefresh: forceRefresh);
  }

  void invalidateRange(StatsRange range) {
    final marker = '|$_sourceKey|${range.name}|';
    final keys = <String>{..._cache.keys, ..._inFlight.keys}
        .where((key) => key.contains(marker))
        .toList();
    for (final key in keys) {
      _invalidateKey(key);
    }
    _invalidateCatalog();
  }

  void invalidateDay(DateTime day) {
    final normalized = DateTime(day.year, day.month, day.day);
    _invalidateKey(_dayKey(normalized));
    _invalidateCatalog();
  }

  String get _catalogKey => 'catalog|$_sourceKey';

  String _rangeKey(String type, StatsRange range, DateTime anchor) {
    return '$type|$_sourceKey|${range.name}|${_dateKey(anchor)}';
  }

  String _dayKey(DateTime day) {
    return 'day|$_sourceKey|${_dateKey(day)}';
  }

  String _dateKey(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  void _invalidateCatalog() {
    _invalidateKey(_catalogKey);
  }

  void _invalidateKey(String key) {
    _cache.remove(key);
    _inFlight.remove(key);
    _generations[key] = (_generations[key] ?? 0) + 1;
  }

  Future<T> _cached<T>({
    required String key,
    required Future<T> Function() loader,
    bool forceRefresh = false,
  }) async {
    if (forceRefresh) _invalidateKey(key);

    final now = _clock();
    final entry = _cache[key];
    if (entry != null) {
      if (entry is _CacheEntry<T> && !entry.isExpired(now)) {
        return entry.value;
      }
      _cache.remove(key);
    }

    final pending = _inFlight[key];
    if (pending != null) {
      final value = await pending;
      return value as T;
    }

    final generation = _generations[key] ?? 0;
    final future = Future<T>.sync(loader).then((value) {
      if ((_generations[key] ?? 0) == generation) {
        _cache[key] = _CacheEntry<T>(
          value: value,
          expiresAt: _clock().add(cacheTtl),
        );
      }
      return value;
    });
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    }
  }

  Future<Map<String, ModelSongs>> _loadCatalog() {
    return _cached<Map<String, ModelSongs>>(
      key: _catalogKey,
      loader: _songCatalogLoader,
    );
  }

  Future<StatsDailyBundle> _fetchDaily(
    StatsRange range,
    DateTime now,
  ) async {
    final window = statsRangeWindow(range, now: now);
    final previous = statsPreviousWindow(range, now: now);
    final fetchStart = previous?.start ?? window.start;
    final points = await source.fetchDaily(fetchStart, window.endExclusive);

    final current = <StatsDailyPoint>[];
    final previousPoints = <StatsDailyPoint>[];
    for (final point in points) {
      if (_inWindow(point.day, window)) current.add(point);
      if (previous != null && _inWindow(point.day, previous)) {
        previousPoints.add(point);
      }
    }

    final previousTotalSeconds = previous == null
        ? 0
        : previousPoints.fold<int>(
            0,
            (sum, point) => sum + point.totalSeconds,
          );
    final playCounts = current
        .map((point) => point.playCount)
        .whereType<int>();
    final dailyPlayCount = playCounts.isEmpty
        ? null
        : playCounts.fold<int>(0, (sum, count) => sum + count);

    return StatsDailyBundle(
      current: current,
      previousTotalSeconds: previousTotalSeconds,
      dailyPlayCount: dailyPlayCount,
      hasPrevious: previous != null,
    );
  }

  Future<List<StatsArtistRow>> _fetchArtists(
    StatsRange range,
    DateTime now,
  ) async {
    final window = statsRangeWindow(range, now: now);
    final totals = await source.fetchArtists(
      window.start,
      window.endExclusive,
    );
    return [
      for (final total in totals)
        StatsArtistRow(
          artistId: total.artistId,
          artistName: total.artistName ?? '',
          plays: total.plays,
          totalSeconds: total.totalSeconds,
          artUri: total.artUri ?? _mappers.getArtistImageUrl(total.artistId),
        ),
    ];
  }

  Future<List<StatsSongRow>> _fetchSongs(
    StatsRange range,
    DateTime now,
  ) async {
    final window = statsRangeWindow(range, now: now);
    final totals = range == StatsRange.all
        ? await source.fetchAllTimeSongs()
        : await source.fetchSongs(window.start, window.endExclusive);
    final catalog = await _loadCatalog();
    final rows = [
      for (final total in totals) _hydrateSong(total, catalog),
    ];
    final sorted = sortSongRows(rows, byTime: false);
    if (sorted.length <= 100) return sorted;
    return sorted.sublist(0, 100);
  }

  Future<List<StatsDayEvent>> _fetchDay(DateTime day) async {
    final events = await source.fetchDay(day);
    final catalog = await _loadCatalog();
    return [
      for (final event in events)
        StatsDayEvent(
          songId: event.songId,
          playbackStart: event.playbackStart,
          seconds: event.seconds,
          song: catalog[event.songId],
        ),
    ];
  }

  StatsSongRow _hydrateSong(
    PlaybackSongTotal total,
    Map<String, ModelSongs> catalog,
  ) {
    final song = catalog[total.songId];
    if (song == null) {
      return StatsSongRow(
        songId: total.songId,
        title: 'Unknown song',
        artist: '',
        plays: total.plays,
        totalSeconds: total.totalSeconds,
        song: null,
      );
    }
    return StatsSongRow(
      songId: total.songId,
      title: song.title ?? '',
      artist: song.artist ?? '',
      album: song.album,
      albumId: song.albumId,
      artistId: song.artistId,
      artUri: song.albumPicture,
      plays: total.plays,
      totalSeconds: total.totalSeconds,
      song: song,
    );
  }

  bool _inWindow(DateTime day, DateWindow window) {
    final normalized = DateTime(day.year, day.month, day.day);
    return !normalized.isBefore(window.start) &&
        normalized.isBefore(window.endExclusive);
  }
}
