import 'package:flutter/material.dart';
import 'package:jel_music/models/stats.dart';

class StatsRangeSelector extends StatelessWidget {
  const StatsRangeSelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final StatsRange selected;
  final ValueChanged<StatsRange> onChanged;

  String _labelFor(StatsRange range) {
    switch (range) {
      case StatsRange.today:
        return 'Today';
      case StatsRange.week:
        return 'Week';
      case StatsRange.month:
        return 'Month';
      case StatsRange.year:
        return 'Year';
      case StatsRange.all:
        return 'All';
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          for (final range in StatsRange.values) ...[
            ChoiceChip(
              label: Text(_labelFor(range)),
              selected: range == selected,
              onSelected: (_) => onChanged(range),
            ),
            if (range != StatsRange.values.last) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
