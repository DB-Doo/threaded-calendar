import 'dart:ui' show Color;

import '../domain/calendar_models.dart';

final class SupabaseCalendarMapper {
  const SupabaseCalendarMapper._();

  static final _rgbHexPattern = RegExp(r'^[0-9a-fA-F]{6}$');

  static CalendarThread threadFromRow(Map<String, dynamic> row) {
    return CalendarThread(
      id: row['id'] as String,
      name: row['name'] as String,
      group: row['thread_group'] as String,
      color: _colorFromHex(row['color'] as String),
    );
  }

  static TimelineCard cardFromRow(Map<String, dynamic> row) {
    return TimelineCard(
      id: row['id'] as String,
      threadId: row['thread_id'] as String,
      title: row['title'] as String,
      notes: row['notes'] as String?,
      kind: TimelineCardKind.values.byName(row['kind'] as String),
      start: DateTime.parse(row['starts_at'] as String).toUtc(),
      end: DateTime.parse(row['ends_at'] as String).toUtc(),
      syncStatus: _syncStatus(row['sync_status'] as String),
      googleCalendarId: row['google_calendar_id'] as String?,
      googleEventId: row['google_event_id'] as String?,
    );
  }

  static DependencyLink dependencyFromRow(Map<String, dynamic> row) {
    return DependencyLink(
      id: row['id'] as String,
      sourceCardId: row['source_card_id'] as String,
      targetCardId: row['target_card_id'] as String,
    );
  }

  static Map<String, dynamic> cardToRow(TimelineCard card, String ownerId) {
    return {
      'id': card.id,
      'owner_id': ownerId,
      'thread_id': card.threadId,
      'title': card.title,
      'notes': card.notes,
      'kind': card.kind.name,
      'starts_at': card.start.toUtc().toIso8601String(),
      'ends_at': card.end.toUtc().toIso8601String(),
      'sync_status': _syncStatusName(card.syncStatus),
      'google_calendar_id': card.googleCalendarId,
      'google_event_id': card.googleEventId,
    };
  }

  static SyncStatus _syncStatus(String value) {
    return switch (value) {
      'synced' => const SyncStatus.synced(),
      'pending' => const SyncStatus.pending('remote write'),
      'failed' => const SyncStatus.failed('Sync failed'),
      'conflict' => const SyncStatus.conflict('Conflict needs review'),
      _ => throw FormatException('Unknown sync_status value: $value', value),
    };
  }

  static String _syncStatusName(SyncStatus status) {
    return switch (status) {
      PendingSyncStatus() => 'pending',
      FailedSyncStatus() => 'failed',
      ConflictSyncStatus() => 'conflict',
      SyncedStatus() => 'synced',
    };
  }

  static Color _colorFromHex(String value) {
    final normalized = value.startsWith('#') ? value.substring(1) : value;
    if (!_rgbHexPattern.hasMatch(normalized)) {
      throw FormatException(
        'Expected 6 RGB hex characters after optional #: $value',
        value,
      );
    }
    return Color(int.parse('FF$normalized', radix: 16));
  }
}
