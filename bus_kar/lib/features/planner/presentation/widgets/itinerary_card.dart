// lib/features/planner/presentation/widgets/itinerary_card.dart
import 'package:flutter/material.dart';

import 'package:bus_kar/core/widgets/ui_constants.dart';
import 'package:bus_kar/data/models/transit_models.dart';

class ItineraryCard extends StatelessWidget {
  const ItineraryCard({super.key, required this.itinerary, required this.onSelect});

  final JourneyItinerary itinerary;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(kCardRadius),
      child: Ink(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kCardRadius),
          color: theme.colorScheme.surfaceContainerHighest,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.schedule, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '${itinerary.totalDurationMinutes} min · ${itinerary.transfers} transfer${itinerary.transfers == 1 ? '' : 's'}',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: onSelect,
                  child: const Text('Select'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Column(
              children: itinerary.segments.map((segment) => _SegmentTile(segment: segment)).toList(growable: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({required this.segment});

  final JourneySegment segment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = switch (segment.type) {
      JourneySegmentType.walk => Icons.directions_walk,
      JourneySegmentType.ride => Icons.directions_bus,
      JourneySegmentType.transfer => Icons.transfer_within_a_station,
    };

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.primary.withOpacity(0.1),
        foregroundColor: theme.colorScheme.primary,
        child: Icon(icon),
      ),
      title: Text(segment.title),
      subtitle: Text('${segment.startTime} → ${segment.endTime}\n${segment.description}'),
      trailing: Text('${segment.durationMinutes} min'),
    );
  }
}


