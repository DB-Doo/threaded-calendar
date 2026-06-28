import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../data/calendar_repository.dart';
import '../domain/calendar_models.dart';

final class ArchiveView extends StatelessWidget {
  const ArchiveView({
    required this.archive,
    required this.now,
    required this.onRestoreCard,
    required this.onDeleteCardForever,
    required this.onRestoreThread,
    required this.onDeleteThreadForever,
    super.key,
  });

  final CalendarArchiveSnapshot archive;
  final DateTime now;
  final ValueChanged<TimelineCard> onRestoreCard;
  final ValueChanged<TimelineCard> onDeleteCardForever;
  final ValueChanged<CalendarThread> onRestoreThread;
  final ValueChanged<CalendarThread> onDeleteThreadForever;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCards = archive.cards.isNotEmpty;
    final hasThreads = archive.threads.isNotEmpty;

    return SafeArea(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Archive',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (!hasCards && !hasThreads)
                const Expanded(
                  child: Center(child: Text('No recoverable archived items')),
                )
              else
                Expanded(
                  child: ListView(
                    children: [
                      _SectionTitle(
                        title: 'Events',
                        count: archive.cards.length,
                      ),
                      if (!hasCards)
                        const _EmptySection(label: 'No archived events')
                      else
                        for (final card in archive.cards)
                          _ArchiveCardTile(
                            card: card,
                            now: now,
                            onRestore: () => onRestoreCard(card),
                            onDeleteForever: () => onDeleteCardForever(card),
                          ),
                      const SizedBox(height: 16),
                      _SectionTitle(
                        title: 'Projects',
                        count: archive.threads.length,
                      ),
                      if (!hasThreads)
                        const _EmptySection(label: 'No archived projects')
                      else
                        for (final thread in archive.threads)
                          _ArchiveThreadTile(
                            thread: thread,
                            now: now,
                            onRestore: () => onRestoreThread(thread),
                            onDeleteForever: () =>
                                onDeleteThreadForever(thread),
                          ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

final class _ArchiveCardTile extends StatelessWidget {
  const _ArchiveCardTile({
    required this.card,
    required this.now,
    required this.onRestore,
    required this.onDeleteForever,
  });

  final TimelineCard card;
  final DateTime now;
  final VoidCallback onRestore;
  final VoidCallback onDeleteForever;

  @override
  Widget build(BuildContext context) {
    return _ArchiveTile(
      title: card.title,
      subtitle: _subtitle(context, card.archivedAt, card.archiveExpiresAt, now),
      leading: const Icon(Icons.event_outlined),
      onRestore: onRestore,
      onDeleteForever: onDeleteForever,
    );
  }
}

final class _ArchiveThreadTile extends StatelessWidget {
  const _ArchiveThreadTile({
    required this.thread,
    required this.now,
    required this.onRestore,
    required this.onDeleteForever,
  });

  final CalendarThread thread;
  final DateTime now;
  final VoidCallback onRestore;
  final VoidCallback onDeleteForever;

  @override
  Widget build(BuildContext context) {
    return _ArchiveTile(
      title: thread.name,
      subtitle: _subtitle(
        context,
        thread.archivedAt,
        thread.archiveExpiresAt,
        now,
      ),
      leading: Icon(Icons.view_timeline_outlined, color: thread.color),
      onRestore: onRestore,
      onDeleteForever: onDeleteForever,
    );
  }
}

final class _ArchiveTile extends StatelessWidget {
  const _ArchiveTile({
    required this.title,
    required this.subtitle,
    required this.leading,
    required this.onRestore,
    required this.onDeleteForever,
  });

  final String title;
  final String subtitle;
  final Widget leading;
  final VoidCallback onRestore;
  final VoidCallback onDeleteForever;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(onPressed: onRestore, child: const Text('Restore')),
            TextButton(
              onPressed: onDeleteForever,
              child: const Text('Delete forever'),
            ),
          ],
        ),
      ),
    );
  }
}

final class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

String _subtitle(
  BuildContext context,
  DateTime? archivedAt,
  DateTime? archiveExpiresAt,
  DateTime now,
) {
  final archived = archivedAt == null
      ? 'Archived'
      : 'Archived ${MaterialLocalizations.of(context).formatShortDate(archivedAt)}';
  final expiresAt = archiveExpiresAt;
  if (expiresAt == null) {
    return archived;
  }
  final days = max(0, expiresAt.toUtc().difference(now.toUtc()).inDays);
  return '$archived - $days days left';
}
