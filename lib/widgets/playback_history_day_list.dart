import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/stats.dart';
import 'package:jel_music/widgets/stats_state_views.dart';

class PlaybackHistoryDayList extends StatelessWidget {
  const PlaybackHistoryDayList({
    super.key,
    required this.focusedDay,
    required this.events,
    required this.loading,
    required this.error,
    required this.canGoNext,
    required this.onPreviousDay,
    required this.onNextDay,
    required this.onToday,
    required this.onPickDay,
    required this.onRetry,
    required this.onTapEvent,
  });

  final DateTime focusedDay;
  final List<StatsDayEvent> events;
  final bool loading;
  final String? error;
  final bool canGoNext;
  final VoidCallback onPreviousDay;
  final VoidCallback onNextDay;
  final VoidCallback onToday;
  final ValueChanged<DateTime> onPickDay;
  final VoidCallback onRetry;
  final ValueChanged<StatsDayEvent> onTapEvent;

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final firstDate = DateTime(2000, 1, 1);
    var initialDate = DateTime(
      focusedDay.year,
      focusedDay.month,
      focusedDay.day,
    );
    if (initialDate.isBefore(firstDate)) initialDate = firstDate;
    if (initialDate.isAfter(today)) initialDate = today;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: today,
    );
    if (picked != null) {
      onPickDay(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    const headerCount = 2;
    final bodyCount = loading || error != null || events.isEmpty
        ? 1
        : events.length;

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 20),
      itemCount: headerCount + bodyCount,
      itemBuilder: (context, index) {
        if (index == 0) return _buildHeader(context);
        if (index == 1) return _buildSummary(context);

        if (error != null) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: StatsErrorView(message: error!, onRetry: onRetry),
          );
        }
        if (loading) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: StatsLoadingView(),
          );
        }
        if (events.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: StatsEmptyView(message: 'No playback history for this day.'),
          );
        }

        final event = events[index - headerCount];
        return _EventRow(event: event, onTap: () => onTapEvent(event));
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous day',
            onPressed: onPreviousDay,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              DateFormat('EEE, MMM d, yyyy').format(focusedDay),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: 'Next day',
            onPressed: canGoNext ? onNextDay : null,
            icon: const Icon(Icons.chevron_right),
          ),
          IconButton(
            tooltip: 'Pick date',
            onPressed: () => _pickDate(context),
            icon: const Icon(Icons.calendar_today_rounded),
          ),
          TextButton(onPressed: onToday, child: const Text('Today')),
        ],
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final theme = Theme.of(context);
    final totalSeconds = events.fold<int>(
      0,
      (sum, event) => sum + event.seconds,
    );
    final skippedCount = events.where((event) => event.skipped).length;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SummaryMetric(
                  label: 'Total time',
                  value: formatStatsDuration(totalSeconds),
                  theme: theme,
                ),
              ),
              Expanded(
                child: _SummaryMetric(
                  label: 'Plays',
                  value: '${events.length}',
                  theme: theme,
                ),
              ),
              Expanded(
                child: _SummaryMetric(
                  label: 'Skipped plays',
                  value: '$skippedCount',
                  theme: theme,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.theme,
  });

  final String label;
  final String value;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.bodyLarge),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.onTap});

  final StatsDayEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final song = event.song;
    final title = (song?.title?.trim().isNotEmpty ?? false)
        ? song!.title!.trim()
        : event.songId;
    final artist = song?.artist?.trim() ?? '';
    final album = song?.album?.trim() ?? '';
    final subtitle =
        [artist, album].where((part) => part.isNotEmpty).join(' • ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: Text(
                DateFormat('HH:mm').format(event.playbackStart),
                style: theme.textTheme.labelSmall,
              ),
            ),
            _AlbumArt(url: song?.albumPicture),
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
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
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
                  formatClockDuration(event.seconds),
                  style: theme.textTheme.labelMedium,
                ),
                if (event.skipped) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Skipped',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ],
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
