import 'package:flutter/material.dart';
import 'package:jel_music/helpers/stats_formatting.dart';
import 'package:jel_music/models/stats.dart';

class StatsSummaryHeader extends StatelessWidget {
  const StatsSummaryHeader({
    super.key,
    required this.summary,
    required this.loading,
  });

  final StatsSummary? summary;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = summary;

    if (data == null) {
      if (!loading) return const SizedBox.shrink();
      return Card(
        color: theme.canvasColor,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Text('Loading stats…', style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      );
    }

    final delta = data.deltaPercent;
    final deltaText = delta == null
        ? null
        : '${delta >= 0 ? '↑' : '↓'}${formatStatsPercent(delta.abs())}';

    return Card(
      color: theme.canvasColor,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (data.rangeLabel.isNotEmpty)
              Text(data.rangeLabel, style: theme.textTheme.labelSmall),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _SummaryMetric(
                    label: 'Listening time',
                    value: formatStatsDuration(data.totalSeconds),
                    badge: deltaText == null
                        ? null
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              deltaText,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                  ),
                ),
                Expanded(
                  child: _SummaryMetric(
                    label: 'Plays',
                    value: '${data.plays ?? '—'}',
                  ),
                ),
                Expanded(
                  child: _SummaryMetric(
                    label: 'Artists',
                    value: '${data.uniqueArtists ?? '—'}',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.badge,
  });

  final String label;
  final String value;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 4),
        Text(value, style: theme.textTheme.bodyLarge),
        if (badge != null) ...[const SizedBox(height: 6), badge!],
      ],
    );
  }
}
