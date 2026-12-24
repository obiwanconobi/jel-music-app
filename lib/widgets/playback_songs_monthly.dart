import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:jel_music/helpers/stats_aggregations.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

class PlaybackSongsMonthly extends StatefulWidget {
  const PlaybackSongsMonthly({
    super.key,
    required this.songs,
    required this.totalSeconds,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onPlay,
    required this.onOpenAlbum,
  });

  final List<StatsSongRow> songs;
  final int totalSeconds;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final void Function(StatsSongRow song, int index) onPlay;
  final ValueChanged<StatsSongRow> onOpenAlbum;

  @override
  State<PlaybackSongsMonthly> createState() => _PlaybackSongsMonthlyState();
}

class _PlaybackSongsMonthlyState extends State<PlaybackSongsMonthly> {
  bool _sortByTime = false;

  @override
  Widget build(BuildContext context) {
    final sorted = sortSongRows(widget.songs, byTime: _sortByTime);
    final hasRows =
        !widget.loading && widget.error == null && sorted.isNotEmpty;
    final bodyCount = hasRows ? sorted.length : 1;

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: 1 + bodyCount,
      itemBuilder: (context, index) {
        if (index == 0) return _buildHeader();

        if (widget.error != null) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: StatsErrorView(
              message: widget.error!,
              onRetry: widget.onRetry,
            ),
          );
        }
        if (widget.loading) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: StatsLoadingView(),
          );
        }
        if (sorted.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: StatsEmptyView(message: 'No song plays for this range.'),
          );
        }

        final rowIndex = index - 1;
        final row = sorted[rowIndex];
        final share = widget.totalSeconds <= 0
            ? 0.0
            : row.totalSeconds / widget.totalSeconds * 100;
        return _SongRow(
          rank: rowIndex + 1,
          row: row,
          sharePercent: share,
          onTap: () => widget.onPlay(row, rowIndex),
          onOpenAlbum: row.album != null
              ? () => widget.onOpenAlbum(row)
              : null,
        );
      },
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('Plays'),
            selected: !_sortByTime,
            onSelected: (_) => setState(() => _sortByTime = false),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            label: const Text('Time'),
            selected: _sortByTime,
            onSelected: (_) => setState(() => _sortByTime = true),
          ),
        ],
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.rank,
    required this.row,
    required this.sharePercent,
    required this.onTap,
    required this.onOpenAlbum,
  });

  final int rank;
  final StatsSongRow row;
  final double sharePercent;
  final VoidCallback onTap;
  final VoidCallback? onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trimmedTitle = row.title.trim();
    final title = trimmedTitle.isNotEmpty ? trimmedTitle : row.songId;
    final artist = row.artist.trim();

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text('$rank', style: theme.textTheme.labelSmall),
            ),
            _AlbumArt(url: row.artUri),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (artist.isNotEmpty)
                    Text(
                      artist,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${row.plays} plays',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatStatsDuration(row.totalSeconds),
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
            IconButton(
              tooltip: 'Open album',
              onPressed: onOpenAlbum,
              icon: const Icon(Icons.album_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlbumArt extends StatelessWidget {
  const _AlbumArt({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final imageUrl = url?.trim() ?? '';
    if (imageUrl.isEmpty) {
      return const _AlbumArtPlaceholder();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: CachedNetworkImage(
        imageUrl: imageUrl,
        width: 44,
        height: 44,
        fit: BoxFit.cover,
        memCacheHeight: 150,
        memCacheWidth: 150,
        placeholder: (context, url) => const _AlbumArtPlaceholder(),
        errorWidget: (context, url, error) => const _AlbumArtPlaceholder(),
      ),
    );
  }
}

class _AlbumArtPlaceholder extends StatelessWidget {
  const _AlbumArtPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(
        Icons.music_note_rounded,
        size: 22,
        color: theme.colorScheme.onSecondaryContainer,
      ),
    );
  }
}
