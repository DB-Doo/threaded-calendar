import 'package:flutter_test/flutter_test.dart';
import 'package:threaded_calendar/features/calendar/data/supabase_calendar_repository.dart';
import 'package:threaded_calendar/features/calendar/domain/calendar_models.dart';

void main() {
  test('thread row maps to calendar thread with prefixed color', () {
    final thread = SupabaseCalendarMapper.threadFromRow({
      'id': 'thread-1',
      'name': 'Wheat export',
      'thread_group': 'Company work',
      'color': '#7C3AED',
    });

    expect(thread.id, 'thread-1');
    expect(thread.name, 'Wheat export');
    expect(thread.group, 'Company work');
    expect(thread.color.toARGB32(), 0xFF7C3AED);
  });

  test('thread row maps to calendar thread with bare color', () {
    final thread = SupabaseCalendarMapper.threadFromRow({
      'id': 'thread-2',
      'name': 'Cereal launch',
      'thread_group': 'Company work',
      'color': '0284C7',
    });

    expect(thread.color.toARGB32(), 0xFF0284C7);
  });

  test('card row maps to timeline card', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'card-1',
      'thread_id': 'thread-1',
      'title': 'Supplier quote',
      'notes': 'Call before signing',
      'kind': 'event',
      'starts_at': '2026-05-19T10:00:00.000Z',
      'ends_at': '2026-05-19T11:00:00.000Z',
      'sync_status': 'synced',
      'google_calendar_id': 'primary',
      'google_event_id': 'google-1',
    });

    expect(card.id, 'card-1');
    expect(card.title, 'Supplier quote');
    expect(card.googleEventId, 'google-1');
  });

  test('card row maps all persisted sync statuses', () {
    final expectations = <String, TypeMatcher<SyncStatus>>{
      'synced': isA<SyncedStatus>(),
      'pending': isA<PendingSyncStatus>(),
      'failed': isA<FailedSyncStatus>(),
      'conflict': isA<ConflictSyncStatus>(),
    };

    for (final MapEntry(:key, :value) in expectations.entries) {
      final card = SupabaseCalendarMapper.cardFromRow({
        'id': 'card-$key',
        'thread_id': 'thread-1',
        'title': 'Supplier quote',
        'notes': null,
        'kind': 'event',
        'starts_at': '2026-05-19T10:00:00.000Z',
        'ends_at': '2026-05-19T11:00:00.000Z',
        'sync_status': key,
        'google_calendar_id': null,
        'google_event_id': null,
      });

      expect(card.syncStatus, value);
    }
  });

  test('card row rejects unknown sync status', () {
    expect(
      () => SupabaseCalendarMapper.cardFromRow({
        'id': 'card-1',
        'thread_id': 'thread-1',
        'title': 'Supplier quote',
        'notes': null,
        'kind': 'event',
        'starts_at': '2026-05-19T10:00:00.000Z',
        'ends_at': '2026-05-19T11:00:00.000Z',
        'sync_status': 'done-ish',
        'google_calendar_id': null,
        'google_event_id': null,
      }),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('Unknown sync_status'),
        ),
      ),
    );
  });

  test('card row normalizes offset timestamps to utc instants', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'card-1',
      'thread_id': 'thread-1',
      'title': 'Supplier quote',
      'notes': null,
      'kind': 'event',
      'starts_at': '2026-05-19T05:00:00.000-05:00',
      'ends_at': '2026-05-19T06:00:00.000-05:00',
      'sync_status': 'synced',
      'google_calendar_id': null,
      'google_event_id': null,
    });

    expect(card.start, DateTime.utc(2026, 5, 19, 10));
    expect(card.end, DateTime.utc(2026, 5, 19, 11));
  });

  test('dependency row maps to dependency link', () {
    final dependency = SupabaseCalendarMapper.dependencyFromRow({
      'id': 'dependency-1',
      'source_card_id': 'source-card',
      'target_card_id': 'target-card',
    });

    expect(dependency.id, 'dependency-1');
    expect(dependency.sourceCardId, 'source-card');
    expect(dependency.targetCardId, 'target-card');
  });

  test('card maps to row with owner, utc dates, sync, and google fields', () {
    final card = TimelineCard(
      id: 'card-1',
      threadId: 'thread-1',
      title: 'Supplier quote',
      notes: 'Call before signing',
      kind: TimelineCardKind.task,
      start: DateTime.parse('2026-05-19T05:00:00.000-05:00'),
      end: DateTime.parse('2026-05-19T06:00:00.000-05:00'),
      syncStatus: const SyncStatus.pending('create'),
      googleCalendarId: 'primary',
      googleEventId: 'google-1',
    );

    final row = SupabaseCalendarMapper.cardToRow(card, 'owner-1');

    expect(row['id'], 'card-1');
    expect(row['owner_id'], 'owner-1');
    expect(row['thread_id'], 'thread-1');
    expect(row['title'], 'Supplier quote');
    expect(row['notes'], 'Call before signing');
    expect(row['kind'], 'task');
    expect(row['starts_at'], '2026-05-19T10:00:00.000Z');
    expect(row['ends_at'], '2026-05-19T11:00:00.000Z');
    expect(row['sync_status'], 'pending');
    expect(row['google_calendar_id'], 'primary');
    expect(row['google_event_id'], 'google-1');
  });

  test('card maps all sync statuses to persisted values', () {
    final expectations = <SyncStatus, String>{
      const SyncStatus.synced(): 'synced',
      const SyncStatus.pending('update'): 'pending',
      const SyncStatus.failed('network'): 'failed',
      const SyncStatus.conflict('remote changed'): 'conflict',
    };

    for (final MapEntry(:key, :value) in expectations.entries) {
      final row = SupabaseCalendarMapper.cardToRow(
        _cardWithSyncStatus(key),
        'owner-1',
      );

      expect(row['sync_status'], value);
    }
  });

  test('thread row rejects malformed color', () {
    for (final color in ['#12345', '1234567', '#GGGGGG']) {
      expect(
        () => SupabaseCalendarMapper.threadFromRow({
          'id': 'thread-1',
          'name': 'Wheat export',
          'thread_group': 'Company work',
          'color': color,
        }),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('Expected 6 RGB hex characters'),
          ),
        ),
      );
    }
  });
}

TimelineCard _cardWithSyncStatus(SyncStatus syncStatus) {
  return TimelineCard(
    id: 'card-1',
    threadId: 'thread-1',
    title: 'Supplier quote',
    kind: TimelineCardKind.event,
    start: DateTime.utc(2026, 5, 19, 10),
    end: DateTime.utc(2026, 5, 19, 11),
    syncStatus: syncStatus,
  );
}
