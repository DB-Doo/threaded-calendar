import 'dart:ui' show Color;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/calendar_models.dart';
import 'calendar_repository.dart';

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

final class SupabaseCalendarRepository implements CalendarRepository {
  SupabaseCalendarRepository(this._client);

  static const _calendarSyncFunctionName = 'calendar-sync';
  static const _primaryCalendarId = 'primary';
  static const _googleWriteFailureMessage = 'Google Calendar write failed';

  final SupabaseClient _client;

  String get _ownerId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError(
        'Google sign-in is required before calendar data can sync.',
      );
    }
    return user.id;
  }

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    final ownerId = _ownerId;
    final weekStart = _weekStart(visibleDate);
    final weekEnd = weekStart.add(const Duration(days: 7));
    final startFilter = weekStart.toIso8601String();
    final endFilter = weekEnd.toIso8601String();

    final threadRows = await _client
        .from('calendar_threads')
        .select()
        .eq('owner_id', ownerId)
        .order('created_at', ascending: true);
    final cardRows = await _client
        .from('timeline_cards')
        .select()
        .eq('owner_id', ownerId)
        .gte('starts_at', startFilter)
        .lt('starts_at', endFilter)
        .order('starts_at', ascending: true);
    final dependencyRows = await _client
        .from('dependency_links')
        .select()
        .eq('owner_id', ownerId)
        .order('created_at', ascending: true);

    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: List.unmodifiable(
        threadRows.map(SupabaseCalendarMapper.threadFromRow),
      ),
      cards: List.unmodifiable(
        cardRows.map(SupabaseCalendarMapper.cardFromRow),
      ),
      dependencies: List.unmodifiable(
        dependencyRows.map(SupabaseCalendarMapper.dependencyFromRow),
      ),
    );
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) async {
    final ownerId = _ownerId;
    final syncedCard = await _writeGoogle(operation: 'create', card: card);
    final row = await _client
        .from('timeline_cards')
        .insert(SupabaseCalendarMapper.cardToRow(syncedCard, ownerId))
        .select()
        .single();
    return SupabaseCalendarMapper.cardFromRow(row);
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) async {
    final ownerId = _ownerId;
    final syncedCard = await _writeGoogle(operation: 'update', card: card);
    final row = await _client
        .from('timeline_cards')
        .update(SupabaseCalendarMapper.cardToRow(syncedCard, ownerId))
        .eq('id', syncedCard.id)
        .eq('owner_id', ownerId)
        .select()
        .single();
    return SupabaseCalendarMapper.cardFromRow(row);
  }

  @override
  Future<TimelineCard> rescheduleCard({
    required String cardId,
    required DateTime start,
    required DateTime end,
  }) async {
    final ownerId = _ownerId;
    final card = await _loadCard(cardId: cardId, ownerId: ownerId);
    return updateCard(card.rescheduled(start: start, end: end));
  }

  @override
  Future<void> deleteCard(String cardId) async {
    final ownerId = _ownerId;
    final card = await _loadCard(cardId: cardId, ownerId: ownerId);
    if (card.googleEventId?.trim().isNotEmpty == true) {
      final syncedCard = await _writeGoogle(operation: 'delete', card: card);
      if (syncedCard.syncStatus.isFailed) {
        await _client
            .from('timeline_cards')
            .update(SupabaseCalendarMapper.cardToRow(syncedCard, ownerId))
            .eq('id', cardId)
            .eq('owner_id', ownerId);
        return;
      }
    }
    await _client
        .from('timeline_cards')
        .delete()
        .eq('id', cardId)
        .eq('owner_id', ownerId);
  }

  Future<TimelineCard> _loadCard({
    required String cardId,
    required String ownerId,
  }) async {
    final row = await _client
        .from('timeline_cards')
        .select()
        .eq('id', cardId)
        .eq('owner_id', ownerId)
        .single();
    return SupabaseCalendarMapper.cardFromRow(row);
  }

  Future<TimelineCard> _writeGoogle({
    required String operation,
    required TimelineCard card,
  }) async {
    final response = await _client.functions.invoke(
      _calendarSyncFunctionName,
      body: {'operation': operation, 'card': _calendarSyncCard(card)},
    );
    final data = response.data;
    if (data is! Map || data['ok'] != true) {
      final message = data is Map ? data['errorMessage'] : null;
      return card.copyWith(
        syncStatus: SyncStatus.failed(
          message is String && message.isNotEmpty
              ? message
              : _googleWriteFailureMessage,
        ),
      );
    }

    final googleEventId = data['googleEventId'];
    return card.copyWith(
      googleEventId: googleEventId is String && googleEventId.isNotEmpty
          ? googleEventId
          : card.googleEventId,
      syncStatus: const SyncStatus.synced(),
    );
  }

  Map<String, dynamic> _calendarSyncCard(TimelineCard card) {
    return {
      'id': card.id,
      'threadId': card.threadId,
      'title': card.title,
      'startsAt': card.start.toUtc().toIso8601String(),
      'endsAt': card.end.toUtc().toIso8601String(),
      'googleCalendarId': card.googleCalendarId ?? _primaryCalendarId,
      'googleEventId': card.googleEventId,
    };
  }

  static DateTime _weekStart(DateTime visibleDate) {
    final date = DateTime.utc(
      visibleDate.year,
      visibleDate.month,
      visibleDate.day,
    );
    return date.subtract(Duration(days: date.weekday - DateTime.monday));
  }
}
