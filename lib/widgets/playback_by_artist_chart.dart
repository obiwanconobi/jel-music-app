import 'package:cached_network_image/cached_network_image.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:jel_music/helpers/stats_aggregations.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

class PlaybackByArtistChart extends StatelessWidget {
  const PlaybackByArtistChart({
    super.key,
    required this.artists,
    required this.loading,
    required this.error,
    required this.unsupported,
    required this.onRetry,
    required this.onTapArtist,
  });

  final List<StatsArtistRow> artists;
  final bool loading;
  final String? error;
  final bool unsupported;
  final VoidCallback onRetry;
  final ValueChanged<StatsArtistRow> onTapArtist;

  static const _topCount = 5;
  static const _sliceColors = <Color>[
    Color.fromRGBO(204, 223, 32, 1),
    Color.fromRGBO(14, 63, 92, 1),
    Color.fromRGBO(104, 23, 132, 1),
    Color.fromRGBO(44, 23, 232, 1),
    Color.fromRGBO(204, 23, 32, 1),
  ];
  static const _otherColor = Color.fromRGBO(123, 107, 255, 1.0);

  List<StatsArtistRow> _sortedArtists() {
    final indexed = artists.asMap().entries.toList();
    indexed.sort((a, b) {
      final bySeconds = b.value.totalSeconds.compareTo(a.value.totalSeconds);
      if (bySeconds != 0) return bySeconds;
      return a.key.compareTo(b.key);
    });
    return [for (final entry in indexed) entry.value];
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return _stateScroll(
        StatsErrorView(message: error!, onRetry: onRetry),
      );
    }
    if (loading) {
      return _stateScroll(const StatsLoadingView());
    }
    if (unsupported) {
      return _stateScroll(
        const StatsEmptyView(
          message: 'Artist playback stats are not available for this server.',
        ),
      );
    }

    final slices = buildArtistSlices(artists, topCount: _topCount);
    if (slices.isEmpty) {
      return _stateScroll(
        const StatsEmptyView(
          message: 'No artist listening data for this range.',
        ),
      );
    }

    final sorted = _sortedArtists();
    final totalSeconds = sorted.fold<int>(
      0,
      (sum, artist) => sum + artist.totalSeconds,
    );
    final others = slices.where((slice) => slice.isOther).toList();

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: PieChart(
              PieChartData(
                centerSpaceRadius: 60,
                sectionsSpace: 2,
                startDegreeOffset: -90,
                sections: [
                  for (var i = 0; i < slices.length; i++)
                    PieChartSectionData(
                      value: slices[i].totalSeconds.toDouble(),
                      color: slices[i].isOther
                          ? _otherColor
                          : _sliceColors[i % _sliceColors.length],
                      title: '${slices[i].label} '
                          '${formatStatsPercent(slices[i].percent)}',
                      showTitle: false,
                    ),
                ],
              ),
            ),
          ),
          if (others.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _ColorDot(color: _otherColor),
                  const SizedBox(width: 6),
                  Text(
                    'Others',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${formatStatsDuration(others.first.totalSeconds)} · '
                    '${formatStatsPercent(others.first.percent)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          for (var i = 0; i < sorted.length; i++)
            _ArtistRow(
              artist: sorted[i],
              color: i < _topCount
                  ? _sliceColors[i % _sliceColors.length]
                  : _otherColor,
              sharePercent: totalSeconds <= 0
                  ? 0
                  : sorted[i].totalSeconds / totalSeconds * 100,
              onTap: () => onTapArtist(sorted[i]),
            ),
        ],
      ),
    );
  }

  Widget _stateScroll(Widget child) {
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: 1,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: child,
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _ArtistRow extends StatelessWidget {
  const _ArtistRow({
    required this.artist,
    required this.color,
    required this.sharePercent,
    required this.onTap,
  });

  final StatsArtistRow artist;
  final Color color;
  final double sharePercent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmedName = artist.artistName.trim();
    final name = trimmedName.isNotEmpty ? trimmedName : 'Unknown artist';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            _ColorDot(color: color),
            const SizedBox(width: 10),
            _ArtistArt(url: artist.artUri),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: theme.textTheme.bodyMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatStatsDuration(artist.totalSeconds),
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${artist.plays} plays',
                      style: theme.textTheme.labelSmall,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatStatsPercent(sharePercent),
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtistArt extends StatelessWidget {
  const _ArtistArt({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final imageUrl = url?.trim() ?? '';
    if (imageUrl.isEmpty) {
      return const _ArtistArtPlaceholder();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: CachedNetworkImage(
        imageUrl: imageUrl,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        memCacheHeight: 120,
        memCacheWidth: 120,
        placeholder: (context, url) => const _ArtistArtPlaceholder(),
        errorWidget: (context, url, error) => const _ArtistArtPlaceholder(),
      ),
    );
  }
}

class _ArtistArtPlaceholder extends StatelessWidget {
  const _ArtistArtPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.person_rounded,
        size: 20,
        color: theme.colorScheme.onSecondaryContainer,
      ),
    );
  }
}
