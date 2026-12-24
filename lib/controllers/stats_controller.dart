import 'package:flutter/foundation.dart';

import '../helpers/stats_aggregations.dart';
import '../helpers/stats_formatting.dart';
import '../helpers/stats_messages.dart';
import '../models/stats.dart';
import '../services/playback_stats_service.dart';

class StatsController extends ChangeNotifier {
  StatsController(this.service, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _focusedDay = _normalizeDay(_clock());
    _artistsUnsupported = !service.supportsArtists;
  }

  final PlaybackStatsService service;
  final DateTime Function() _clock;

  StatsRange _range = StatsRange.week;
  int _selectedTab = 0;
  late DateTime _focusedDay;

  StatsSummary? _summary;
  StatsDailyBundle? _dailyBundle;
  List<StatsArtistRow>? _artists;
  List<StatsSongRow>? _songs;
  List<StatsDayEvent>? _dayEvents;

  bool _loadingRange = false;
  bool _refreshing = false;
  bool _loadingDay = false;
  bool _loadingSongs = false;
  bool _loadingArtists = false;
  String? _rangeError;
  String? _dayError;
  String? _songsError;
  String? _artistsError;
  bool _artistsUnsupported = false;
  bool _hasRefreshError = false;

  int _rangeToken = 0;
  int _dayToken = 0;
  bool _disposed = false;

  StatsRange get range => _range;
  int get selectedTab => _selectedTab;
  DateTime get focusedDay => _focusedDay;
  StatsSummary? get summary => _summary;
  StatsDailyBundle? get dailyBundle => _dailyBundle;
  List<StatsArtistRow>? get artists => _artists;
  List<StatsSongRow>? get songs => _songs;
  List<StatsDayEvent>? get dayEvents => _dayEvents;
  bool get loadingRange => _loadingRange;
  bool get refreshing => _refreshing;
  bool get loadingDay => _loadingDay;
  bool get loadingSongs => _loadingSongs;
  bool get loadingArtists => _loadingArtists;
  String? get rangeError => _rangeError;
  String? get dayError => _dayError;
  String? get songsError => _songsError;
  String? get artistsError => _artistsError;
  bool get artistsUnsupported => _artistsUnsupported;
  bool get hasRefreshError => _hasRefreshError;
  bool get canGoNextDay => _focusedDay.isBefore(_today());

  Future<void> init() async {
    if (_disposed) return;
    final token = ++_rangeToken;
    _refreshing = false;
    _dailyBundle = null;
    _summary = null;
    _artists = null;
    _songs = null;
    _rangeError = null;
    _artistsError = null;
    _songsError = null;
    _hasRefreshError = false;
    _loadingRange = true;
    _loadingArtists = !_artistsUnsupported;
    _loadingSongs = _selectedTab == 1;
    notifyListeners();

    final rangeFuture = _fetchRangeParts(
      token,
      forceRefresh: false,
      isRefresh: false,
      includeSongs: _selectedTab == 1,
    );
    final dayFuture = _loadDay();
    await Future.wait([rangeFuture, dayFuture]);

    if (_disposed || token != _rangeToken) return;
    _loadingRange = false;
    _loadingArtists = false;
    _loadingSongs = false;
    _rebuildSummary();
    notifyListeners();
  }

  Future<void> selectRange(StatsRange next) async {
    if (_disposed) return;
    _range = next;
    final token = ++_rangeToken;
    final includeSongs = _selectedTab == 1;
    _refreshing = false;
    _dailyBundle = null;
    _summary = null;
    _artists = null;
    _songs = null;
    _rangeError = null;
    _artistsError = null;
    _songsError = null;
    _hasRefreshError = false;
    _loadingRange = true;
    _loadingArtists = !_artistsUnsupported;
    _loadingSongs = includeSongs;
    notifyListeners();

    await _fetchRangeParts(
      token,
      forceRefresh: false,
      isRefresh: false,
      includeSongs: includeSongs,
    );
    if (_disposed || token != _rangeToken) return;
    _loadingRange = false;
    _loadingArtists = false;
    if (includeSongs) _loadingSongs = false;
    _rebuildSummary();
    notifyListeners();
  }

  Future<void> selectTab(int index) async {
    if (_disposed || index < 0 || index > 3) return;
    final changed = _selectedTab != index;
    _selectedTab = index;
    if (changed) notifyListeners();

    if (index == 0) {
      if (_dayEvents == null && !_loadingDay && _dayError == null) {
        await _loadDay();
      }
    } else if (index == 1) {
      if (_songs == null && !_loadingSongs && _songsError == null) {
        await _loadSongsAction();
      }
    }
  }

  Future<void> selectDay(DateTime day) async {
    if (_disposed) return;
    var target = _normalizeDay(day);
    final today = _today();
    if (target.isAfter(today)) target = today;
    _focusedDay = target;
    await _loadDay();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final token = ++_rangeToken;
    _refreshing = true;
    _hasRefreshError = false;
    _loadingRange = false;
    _loadingArtists = false;
    _loadingSongs = false;
    _loadingDay = false;
    notifyListeners();

    final futures = <Future<void>>[
      _loadDailyPart(token, forceRefresh: true, isRefresh: true),
      if (!_artistsUnsupported)
        _loadArtistsPart(token, forceRefresh: true, isRefresh: true),
      if (_selectedTab == 1)
        _loadSongsPart(token, forceRefresh: true, isRefresh: true),
      if (_selectedTab == 0) _loadDay(forceRefresh: true, isRefresh: true),
    ];
    await Future.wait(futures);

    if (_disposed || token != _rangeToken) return;
    _refreshing = false;
    _rebuildSummary();
    notifyListeners();
  }

  Future<void> retryCurrent() async {
    if (_disposed) return;
    final rangeFailed =
        _rangeError != null || (!_artistsUnsupported && _artistsError != null);
    if (rangeFailed) {
      await _retryRange();
      if (_disposed) return;
    }
    if (_selectedTab == 1 && _songsError != null) {
      await _loadSongsAction();
    } else if (_selectedTab == 0 && _dayError != null) {
      await _loadDay();
    } else if (!rangeFailed && _hasRefreshError) {
      await refresh();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<void> _retryRange() async {
    final token = ++_rangeToken;
    final reloadArtists = !_artistsUnsupported;
    _refreshing = false;
    _rangeError = null;
    if (reloadArtists) _artistsError = null;
    _hasRefreshError = false;
    _loadingRange = true;
    _loadingArtists = reloadArtists;
    notifyListeners();

    final futures = <Future<void>>[
      _loadDailyPart(token, forceRefresh: false, isRefresh: false),
      if (reloadArtists)
        _loadArtistsPart(token, forceRefresh: false, isRefresh: false),
    ];
    await Future.wait(futures);
    if (_disposed || token != _rangeToken) return;
    _loadingRange = false;
    _loadingArtists = false;
    _rebuildSummary();
    notifyListeners();
  }

  Future<void> _fetchRangeParts(
    int token, {
    required bool forceRefresh,
    required bool isRefresh,
    required bool includeSongs,
  }) async {
    final futures = <Future<void>>[
      _loadDailyPart(token, forceRefresh: forceRefresh, isRefresh: isRefresh),
      if (!_artistsUnsupported)
        _loadArtistsPart(
          token,
          forceRefresh: forceRefresh,
          isRefresh: isRefresh,
        ),
      if (includeSongs)
        _loadSongsPart(token, forceRefresh: forceRefresh, isRefresh: isRefresh),
    ];
    await Future.wait(futures);
  }

  Future<void> _loadSongsAction() async {
    if (_disposed) return;
    final token = _rangeToken;
    _songs = null;
    _songsError = null;
    _loadingSongs = true;
    notifyListeners();
    await _loadSongsPart(token, forceRefresh: false, isRefresh: false);
    if (_disposed || token != _rangeToken) return;
    _loadingSongs = false;
    notifyListeners();
  }

  Future<void> _loadDailyPart(
    int token, {
    required bool forceRefresh,
    required bool isRefresh,
  }) async {
    try {
      final bundle = await service.loadDaily(
        _range,
        forceRefresh: forceRefresh,
      );
      if (_disposed || token != _rangeToken) return;
      _dailyBundle = bundle;
      _rangeError = null;
    } catch (error, stackTrace) {
      if (_disposed || token != _rangeToken) return;
      await logStatsLoadFailure(
        summary: "Couldn't load daily statistics",
        error: error,
        stackTrace: stackTrace,
        source: 'StatsController.loadDaily',
      );
      if (_disposed || token != _rangeToken) return;
      if (isRefresh && _dailyBundle != null) {
        _hasRefreshError = true;
      } else {
        _rangeError = statsLoadErrorMessage;
      }
    }
  }

  Future<void> _loadArtistsPart(
    int token, {
    required bool forceRefresh,
    required bool isRefresh,
  }) async {
    try {
      final artists = await service.loadArtists(
        _range,
        forceRefresh: forceRefresh,
      );
      if (_disposed || token != _rangeToken) return;
      _artists = artists;
      _artistsError = null;
    } on StatsUnsupportedException {
      if (_disposed || token != _rangeToken) return;
      _artistsUnsupported = true;
      _artists = null;
      _artistsError = null;
    } catch (error, stackTrace) {
      if (_disposed || token != _rangeToken) return;
      await logStatsLoadFailure(
        summary: "Couldn't load artist statistics",
        error: error,
        stackTrace: stackTrace,
        source: 'StatsController.loadArtists',
      );
      if (_disposed || token != _rangeToken) return;
      if (isRefresh && _artists != null) {
        _hasRefreshError = true;
      } else {
        _artistsError = statsLoadErrorMessage;
        if (!isRefresh) _artists = null;
      }
    }
  }

  Future<void> _loadSongsPart(
    int token, {
    required bool forceRefresh,
    required bool isRefresh,
  }) async {
    try {
      final songs = await service.loadSongs(_range, forceRefresh: forceRefresh);
      if (_disposed || token != _rangeToken) return;
      _songs = songs;
      _songsError = null;
    } catch (error, stackTrace) {
      if (_disposed || token != _rangeToken) return;
      await logStatsLoadFailure(
        summary: "Couldn't load song statistics",
        error: error,
        stackTrace: stackTrace,
        source: 'StatsController.loadSongs',
      );
      if (_disposed || token != _rangeToken) return;
      if (isRefresh && _songs != null) {
        _hasRefreshError = true;
      } else {
        _songsError = statsLoadErrorMessage;
        if (!isRefresh) _songs = null;
      }
    }
  }

  Future<void> _loadDay({
    bool forceRefresh = false,
    bool isRefresh = false,
  }) async {
    if (_disposed) return;
    final token = ++_dayToken;
    if (!isRefresh) {
      _dayEvents = null;
      _dayError = null;
      _loadingDay = true;
      notifyListeners();
    }
    try {
      final events = await service.loadDay(
        _focusedDay,
        forceRefresh: forceRefresh,
      );
      if (_disposed || token != _dayToken) return;
      _dayEvents = events;
      _dayError = null;
    } catch (error, stackTrace) {
      if (_disposed || token != _dayToken) return;
      await logStatsLoadFailure(
        summary: "Couldn't load day history",
        error: error,
        stackTrace: stackTrace,
        source: 'StatsController.loadDay',
      );
      if (_disposed || token != _dayToken) return;
      if (isRefresh && _dayEvents != null) {
        _hasRefreshError = true;
      } else {
        _dayError = statsLoadErrorMessage;
        if (!isRefresh) _dayEvents = null;
      }
    }
    if (_disposed || token != _dayToken) return;
    _loadingDay = false;
    notifyListeners();
  }

  void _rebuildSummary() {
    final bundle = _dailyBundle;
    if (bundle == null) {
      _summary = null;
      return;
    }
    final totalSeconds = bundle.current.fold<int>(
      0,
      (sum, point) => sum + point.totalSeconds,
    );
    final artists = _artists;
    final artistsAvailable = !_artistsUnsupported && artists != null;
    final int? plays = artistsAvailable
        ? artists.fold<int>(0, (sum, artist) => sum + artist.plays)
        : bundle.dailyPlayCount;
    final int? uniqueArtists = artistsAvailable ? artists.length : null;
    final double? deltaPercent = bundle.hasPrevious
        ? computeDeltaPercent(totalSeconds, bundle.previousTotalSeconds)
        : null;
    _summary = StatsSummary(
      totalSeconds: totalSeconds,
      plays: plays,
      uniqueArtists: uniqueArtists,
      deltaPercent: deltaPercent,
      rangeLabel: formatStatsRangeLabel(
        _range,
        statsRangeWindow(_range, now: _clock()),
      ),
    );
  }

  DateTime _today() => _normalizeDay(_clock());

  static DateTime _normalizeDay(DateTime day) =>
      DateTime(day.year, day.month, day.day);
}
