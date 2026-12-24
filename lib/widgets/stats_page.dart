import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:jel_music/controllers/stats_controller.dart';
import 'package:jel_music/helpers/localisation.dart';
import 'package:jel_music/helpers/mappers.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/providers/music_controller_provider.dart';
import 'package:jel_music/services/playback_stats_service.dart';
import 'package:jel_music/widgets/album_page.dart';
import 'package:jel_music/widgets/most_played_songs.dart';
import 'package:jel_music/widgets/playback_by_artist_chart.dart';
import 'package:jel_music/widgets/playback_days_chart.dart';
import 'package:jel_music/widgets/playback_history_day_list.dart';
import 'package:jel_music/widgets/playback_songs_monthly.dart';
import 'package:jel_music/widgets/songs_page.dart';
import 'package:jel_music/widgets/stats_range_selector.dart';
import 'package:jel_music/widgets/stats_summary_header.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

class StatsPage extends StatefulWidget {
  static const pageNum = 4;

  const StatsPage({super.key, this.controller});

  final StatsController? controller;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late final PageController _pageController;
  late final Mappers _mappers = Mappers();
  StatsController? _ownedController;

  StatsController get _controller => widget.controller ?? _ownedController!;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    if (widget.controller == null) {
      _ownedController = StatsController(
        GetIt.instance<PlaybackStatsService>(),
      );
    }
    _controller.init();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ownedController?.dispose();
    super.dispose();
  }

  void _selectRelativeDay(int offset) {
    final focused = _controller.focusedDay;
    _controller.selectDay(
      DateTime(focused.year, focused.month, focused.day + offset),
    );
  }

  void _openDayEventAlbum(StatsDayEvent event) {
    final album = event.album;
    final artist = event.artist;
    if (album == null || artist == null) return;
    if (album.trim().isEmpty || artist.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SongsPage(albumId: album, artistId: artist),
      ),
    );
  }

  void _playSong(StatsSongRow row, int _) {
    if (row.song == null) return;
    final rows = _controller.songs ?? const <StatsSongRow>[];
    final playableRows = [
      for (final candidate in rows)
        if (candidate.song != null) candidate,
    ];
    var startIndex = playableRows.indexWhere(
      (candidate) =>
          identical(candidate, row) || candidate.songId == row.songId,
    );
    if (startIndex < 0) {
      playableRows.add(row);
      startIndex = playableRows.length - 1;
    }
    final streams = [
      for (final candidate in playableRows)
        _mappers.returnStreamModel(candidate.song!),
    ];
    MusicControllerProvider.of(context, listen: false)
        .addPlaylistToQueue(streams, index: startIndex);
  }

  void _openAlbum(StatsSongRow row) {
    final album = row.album;
    if (album == null || album.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SongsPage(albumId: album, artistId: row.artist),
      ),
    );
  }

  void _openArtist(StatsArtistRow artist) {
    final name = artist.artistName;
    if (name.trim().isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => AlbumPage(artistId: name)),
    );
  }

  void _onTrendDayTap(DateTime day) {
    _controller.selectDay(day);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }

  Widget _wrapTab({
    required Key key,
    required String label,
    required StatsController controller,
    required Widget child,
  }) {
    return Semantics(
      key: key,
      label: label,
      container: true,
      explicitChildNodes: true,
      child: RefreshIndicator(
        onRefresh: controller.refresh,
        child: child,
      ),
    );
  }

  Widget _buildTab(StatsController controller, int index) {
    switch (index) {
      case 0:
        return _wrapTab(
          key: const ValueKey('stats-tab-day'),
          label: 'Day',
          controller: controller,
          child: PlaybackHistoryDayList(
            focusedDay: controller.focusedDay,
            events: controller.dayEvents ?? const [],
            loading: controller.loadingDay,
            error: controller.dayError,
            canGoNext: controller.canGoNextDay,
            onPreviousDay: () => _selectRelativeDay(-1),
            onNextDay: () => _selectRelativeDay(1),
            onToday: () => _controller.selectDay(DateTime.now()),
            onPickDay: controller.selectDay,
            onRetry: () {
              controller.retryCurrent();
            },
            onTapEvent: _openDayEventAlbum,
          ),
        );
      case 1:
        final totalSeconds =
            controller.dailyBundle?.current.fold<int>(
              0,
              (sum, point) => sum + point.totalSeconds,
            ) ??
            0;
        return _wrapTab(
          key: const ValueKey('stats-tab-songs'),
          label: 'Songs',
          controller: controller,
          child: PlaybackSongsMonthly(
            songs: controller.songs ?? const [],
            totalSeconds: totalSeconds,
            loading: controller.loadingSongs,
            error: controller.songsError,
            onRetry: () {
              controller.retryCurrent();
            },
            onPlay: _playSong,
            onOpenAlbum: _openAlbum,
          ),
        );
      case 2:
        return _wrapTab(
          key: const ValueKey('stats-tab-artists'),
          label: 'Artists',
          controller: controller,
          child: PlaybackByArtistChart(
            artists: controller.artists ?? const [],
            loading: controller.loadingArtists,
            error: controller.artistsError,
            unsupported: controller.artistsUnsupported,
            onRetry: () {
              controller.retryCurrent();
            },
            onTapArtist: _openArtist,
          ),
        );
      default:
        return _wrapTab(
          key: const ValueKey('stats-tab-trend'),
          label: 'Trend',
          controller: controller,
          child: PlaybackDaysChart(
            points: controller.dailyBundle?.current ?? const [],
            range: controller.range,
            loading: controller.loadingRange,
            error: controller.rangeError,
            onRetry: () {
              controller.retryCurrent();
            },
            onTapDay: _onTrendDayTap,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return SafeArea(
      child: Scaffold(
        appBar: AppBar(
          centerTitle: true,
          title: Text(
            'statistics'.localise(),
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 0, 4, 0),
              child: IconButton(
                icon: const Icon(Icons.format_list_numbered),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const MostPlayedSongs(),
                    ),
                  );
                },
              ),
            ),
            AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                if (controller.refreshing) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                return IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    controller.refresh();
                  },
                );
              },
            ),
          ],
        ),
        body: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return Column(
              children: [
                if (controller.refreshing)
                  const LinearProgressIndicator(minHeight: 2),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: StatsSummaryHeader(
                    summary: controller.summary,
                    loading: controller.loadingRange,
                    error: controller.rangeError ?? controller.artistsError,
                    onRetry: () {
                      controller.retryCurrent();
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: StatsRangeSelector(
                    selected: controller.range,
                    onChanged: (range) {
                      controller.selectRange(range);
                    },
                  ),
                ),
                if (controller.hasRefreshError)
                  _RefreshErrorBanner(
                    onRetry: () {
                      controller.retryCurrent();
                    },
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: SmoothPageIndicator(
                    controller: _pageController,
                    count: StatsPage.pageNum,
                    effect: const WormEffect(),
                    onDotClicked: (index) {
                      _pageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                      );
                    },
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: StatsPage.pageNum,
                    onPageChanged: controller.selectTab,
                    itemBuilder: (context, index) =>
                        _buildTab(controller, index),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RefreshErrorBanner extends StatelessWidget {
  const _RefreshErrorBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Refresh failed. Showing cached data.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              child: Text(
                'Retry',
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
