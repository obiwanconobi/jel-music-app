import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/songs.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

List<StatsSongRow> mostPlayedRowsFromModelSongs(List<ModelSongs> songs) {
  return [
    for (final song in songs)
      StatsSongRow(
        songId: song.id ?? '',
        title: song.title ?? '',
        artist: song.artist ?? '',
        album: song.album,
        albumId: song.albumId,
        artistId: song.artistId,
        artUri: song.albumPicture,
        plays: song.playCount ?? 0,
        totalSeconds: 0,
        song: song,
      ),
  ];
}

class MostPlayedContent extends StatelessWidget {
  const MostPlayedContent({
    super.key,
    required this.songs,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onPlay,
    required this.onOpenAlbum,
  });

  final List<StatsSongRow> songs;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final void Function(StatsSongRow row, int index) onPlay;
  final ValueChanged<StatsSongRow> onOpenAlbum;

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return StatsErrorView(message: error!, onRetry: onRetry);
    }
    if (loading) {
      return const StatsLoadingView();
    }
    if (songs.isEmpty) {
      return const StatsEmptyView(message: 'No songs available');
    }

    final mosaicSongs = songs.take(9).toList(growable: false);
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: songs.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Totals(songs: songs),
              _Mosaic(songs: mosaicSongs),
              const SizedBox(height: 8),
            ],
          );
        }

        final rowIndex = index - 1;
        final row = songs[rowIndex];
        return _SongRow(
          key: ValueKey('most-played-row-$rowIndex'),
          rank: rowIndex + 1,
          row: row,
          onTap: () => onPlay(row, rowIndex),
          onOpenAlbum: (row.album?.trim().isNotEmpty ?? false)
              ? () => onOpenAlbum(row)
              : null,
        );
      },
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.songs});

  final List<StatsSongRow> songs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totalPlays = songs.fold<int>(0, (sum, row) => sum + row.plays);
    final totalSeconds = songs.fold<int>(
      0,
      (sum, row) => sum + row.totalSeconds,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Total: $totalPlays plays', style: theme.textTheme.labelLarge),
          Text(
            formatStatsDuration(totalSeconds),
            style: theme.textTheme.labelLarge,
          ),
        ],
      ),
    );
  }
}

class _Mosaic extends StatelessWidget {
  const _Mosaic({required this.songs});

  final List<StatsSongRow> songs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const itemsPerRow = 3;
    final rows = <Widget>[];
    for (var start = 0; start < songs.length; start += itemsPerRow) {
      final end = start + itemsPerRow < songs.length
          ? start + itemsPerRow
          : songs.length;
      rows.add(
        Row(
          children: [
            for (var i = 0; i < itemsPerRow; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: i < end - start
                      ? _MosaicTile(
                          key: ValueKey('most-played-mosaic-item-${start + i}'),
                          url: songs[start + i].artUri,
                        )
                      : const SizedBox(height: 64),
                ),
              ),
          ],
        ),
      );
    }

    return Container(
      key: const ValueKey('most-played-mosaic'),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: rows),
    );
  }
}

class _MosaicTile extends StatelessWidget {
  const _MosaicTile({super.key, this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final imageUrl = url?.trim() ?? '';
    if (imageUrl.isEmpty) {
      return const SizedBox(height: 64, child: _ArtPlaceholder());
    }
    return SizedBox(
      height: 64,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          fit: BoxFit.cover,
          memCacheHeight: 150,
          memCacheWidth: 150,
          placeholder: (context, url) => const _ArtPlaceholder(),
          errorWidget: (context, url, error) => const _ArtPlaceholder(),
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    super.key,
    required this.rank,
    required this.row,
    required this.onTap,
    required this.onOpenAlbum,
  });

  final int rank;
  final StatsSongRow row;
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
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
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
                Text('${row.plays} plays', style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  formatStatsDuration(row.totalSeconds),
                  style: theme.textTheme.labelSmall,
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
      return const SizedBox(width: 44, height: 44, child: _ArtPlaceholder());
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
        placeholder: (context, url) => const _ArtPlaceholder(),
        errorWidget: (context, url, error) => const _ArtPlaceholder(),
      ),
    );
  }
}

class _ArtPlaceholder extends StatelessWidget {
  const _ArtPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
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
