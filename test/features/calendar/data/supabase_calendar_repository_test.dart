import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';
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

  test('thread row maps archive metadata', () {
    final thread = SupabaseCalendarMapper.threadFromRow({
      'id': 'thread-1',
      'name': 'Wheat export',
      'thread_group': 'Company work',
      'color': '#7C3AED',
      'archived_at': '2026-06-01T00:00:00.000Z',
      'archive_expires_at': '2026-07-01T00:00:00.000Z',
    });

    expect(thread.archivedAt, DateTime.utc(2026, 6));
    expect(thread.archiveExpiresAt, DateTime.utc(2026, 7));
    expect(thread.isArchived, isTrue);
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

  test('card row maps archive metadata', () {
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
      'archived_at': '2026-06-01T00:00:00.000Z',
      'archive_expires_at': '2026-07-01T00:00:00.000Z',
    });

    expect(card.archivedAt, DateTime.utc(2026, 6));
    expect(card.archiveExpiresAt, DateTime.utc(2026, 7));
    expect(card.isArchived, isTrue);
  });

  test('card row maps Google Tasks metadata', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'task-1',
      'thread_id': 'thread-1',
      'title': 'Pay bill',
      'notes': 'Before Friday',
      'kind': 'task',
      'starts_at': '2026-05-22T09:00:00.000Z',
      'ends_at': '2026-05-22T10:00:00.000Z',
      'sync_status': 'synced',
      'google_calendar_id': null,
      'google_event_id': null,
      'google_task_list_id': '@default',
      'google_task_id': 'task-google-1',
      'google_task_status': 'completed',
      'google_task_completed_at': '2026-05-22T15:00:00.000Z',
    });

    expect(card.googleTaskListId, '@default');
    expect(card.googleTaskId, 'task-google-1');
    expect(card.googleTaskStatus, GoogleTaskStatus.completed);
    expect(card.googleTaskCompletedAt, DateTime.utc(2026, 5, 22, 15));
  });

  test('card row trims complete Google Tasks identity', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'task-1',
      'thread_id': 'thread-1',
      'title': 'Pay bill',
      'notes': 'Before Friday',
      'kind': 'task',
      'starts_at': '2026-05-22T09:00:00.000Z',
      'ends_at': '2026-05-22T10:00:00.000Z',
      'sync_status': 'synced',
      'google_calendar_id': null,
      'google_event_id': null,
      'google_task_list_id': ' \t@default\n',
      'google_task_id': '\rtask-google-1\f',
      'google_task_status': 'needsAction',
      'google_task_completed_at': null,
    });

    expect(card.googleTaskListId, '@default');
    expect(card.googleTaskId, 'task-google-1');
    expect(card.isGoogleTaskBacked, isTrue);
  });

  test('card row clears partial Google Tasks identity', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'task-1',
      'thread_id': 'thread-1',
      'title': 'Pay bill',
      'notes': 'Before Friday',
      'kind': 'task',
      'starts_at': '2026-05-22T09:00:00.000Z',
      'ends_at': '2026-05-22T10:00:00.000Z',
      'sync_status': 'synced',
      'google_calendar_id': null,
      'google_event_id': null,
      'google_task_list_id': ' \t\n',
      'google_task_id': 'task-google-1',
      'google_task_status': 'completed',
      'google_task_completed_at': '2026-05-22T15:00:00.000Z',
    });

    expect(card.googleTaskListId, isNull);
    expect(card.googleTaskId, isNull);
    expect(card.isGoogleTaskBacked, isFalse);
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

  test('card row preserves persisted failed sync message', () {
    final card = SupabaseCalendarMapper.cardFromRow({
      'id': 'card-failed',
      'thread_id': 'thread-1',
      'title': 'Supplier quote',
      'notes': null,
      'kind': 'event',
      'starts_at': '2026-05-19T10:00:00.000Z',
      'ends_at': '2026-05-19T11:00:00.000Z',
      'sync_status': 'failed',
      'sync_message': 'Google quota exceeded',
      'google_calendar_id': null,
      'google_event_id': null,
    });

    expect(
      card.syncStatus,
      isA<FailedSyncStatus>().having(
        (status) => status.message,
        'message',
        'Google quota exceeded',
      ),
    );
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

  test('card row rejects unknown Google task status', () {
    expect(
      () => SupabaseCalendarMapper.cardFromRow({
        'id': 'task-1',
        'thread_id': 'thread-1',
        'title': 'Pay bill',
        'notes': null,
        'kind': 'task',
        'starts_at': '2026-05-22T09:00:00.000Z',
        'ends_at': '2026-05-22T10:00:00.000Z',
        'sync_status': 'synced',
        'google_calendar_id': null,
        'google_event_id': null,
        'google_task_list_id': '@default',
        'google_task_id': 'task-google-1',
        'google_task_status': 'done-ish',
        'google_task_completed_at': null,
      }),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('Unknown google_task_status'),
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
    expect(row['sync_message'], 'create');
    expect(row['google_calendar_id'], 'primary');
    expect(row['google_event_id'], 'google-1');
    expect(row['archived_at'], isNull);
    expect(row['archive_expires_at'], isNull);
  });

  test('card maps Google Tasks metadata to row', () {
    final row = SupabaseCalendarMapper.cardToRow(
      TimelineCard(
        id: 'task-1',
        threadId: 'thread-1',
        title: 'Pay bill',
        kind: TimelineCardKind.task,
        start: DateTime.utc(2026, 5, 22, 9),
        end: DateTime.utc(2026, 5, 22, 10),
        syncStatus: const SyncStatus.synced(),
        googleTaskListId: ' @default ',
        googleTaskId: ' task-google-1 ',
        googleTaskStatus: GoogleTaskStatus.completed,
        googleTaskCompletedAt: DateTime.utc(2026, 5, 22, 15),
      ),
      'owner-1',
    );

    expect(row['google_task_list_id'], '@default');
    expect(row['google_task_id'], 'task-google-1');
    expect(row['google_task_status'], 'completed');
    expect(row['google_task_completed_at'], '2026-05-22T15:00:00.000Z');
  });

  test(
    'card clears Google task status row fields without complete identity',
    () {
      final row = SupabaseCalendarMapper.cardToRow(
        TimelineCard(
          id: 'task-1',
          threadId: 'thread-1',
          title: 'Pay bill',
          kind: TimelineCardKind.task,
          start: DateTime.utc(2026, 5, 22, 9),
          end: DateTime.utc(2026, 5, 22, 10),
          syncStatus: const SyncStatus.synced(),
          googleTaskListId: ' @default ',
          googleTaskId: ' \t',
          googleTaskStatus: GoogleTaskStatus.completed,
          googleTaskCompletedAt: DateTime.utc(2026, 5, 22, 15),
        ),
        'owner-1',
      );

      expect(row['google_task_list_id'], isNull);
      expect(row['google_task_id'], isNull);
      expect(row['google_task_status'], isNull);
      expect(row['google_task_completed_at'], isNull);
    },
  );

  test('card normalizes blank Google task identity to row', () {
    final listBlankRow = SupabaseCalendarMapper.cardToRow(
      TimelineCard(
        id: 'task-1',
        threadId: 'thread-1',
        title: 'Pay bill',
        kind: TimelineCardKind.task,
        start: DateTime.utc(2026, 5, 22, 9),
        end: DateTime.utc(2026, 5, 22, 10),
        syncStatus: const SyncStatus.synced(),
        googleTaskListId: '   ',
        googleTaskId: ' task-google-1 ',
      ),
      'owner-1',
    );
    final taskBlankRow = SupabaseCalendarMapper.cardToRow(
      TimelineCard(
        id: 'task-2',
        threadId: 'thread-1',
        title: 'Pay bill',
        kind: TimelineCardKind.task,
        start: DateTime.utc(2026, 5, 22, 9),
        end: DateTime.utc(2026, 5, 22, 10),
        syncStatus: const SyncStatus.synced(),
        googleTaskListId: ' @default ',
        googleTaskId: '\t',
      ),
      'owner-1',
    );

    expect(listBlankRow['google_task_list_id'], isNull);
    expect(listBlankRow['google_task_id'], isNull);

    expect(taskBlankRow['google_task_list_id'], isNull);
    expect(taskBlankRow['google_task_id'], isNull);
  });

  test('card maps archive metadata to row', () {
    final archived = _existingCard().copyWith(
      archivedAt: DateTime.utc(2026, 6),
      archiveExpiresAt: DateTime.utc(2026, 7),
    );

    final row = SupabaseCalendarMapper.cardToRow(archived, 'owner-1');

    expect(row['archived_at'], '2026-06-01T00:00:00.000Z');
    expect(row['archive_expires_at'], '2026-07-01T00:00:00.000Z');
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

  test('card maps failed sync message to row', () {
    final row = SupabaseCalendarMapper.cardToRow(
      _cardWithSyncStatus(const SyncStatus.failed('Google quota exceeded')),
      'owner-1',
    );

    expect(row['sync_status'], 'failed');
    expect(row['sync_message'], 'Google quota exceeded');
  });

  test(
    'Google task metadata migration uses whitespace-trimmed identity checks',
    () {
      final migration = File(
        'supabase/migrations/0003_google_task_metadata.sql',
      ).readAsStringSync();
      const taskListIdentityExpression =
          r"nullif(btrim(google_task_list_id, E' \t\n\r\f\x0b'), '')";
      const taskIdentityExpression =
          r"nullif(btrim(google_task_id, E' \t\n\r\f\x0b'), '')";

      expect(migration, contains('$taskListIdentityExpression is null'));
      expect(migration, contains('$taskIdentityExpression is null'));
      expect(migration, contains('$taskListIdentityExpression is not null'));
      expect(migration, contains('$taskIdentityExpression is not null'));
      expect(
        migration,
        contains(
          'on public.timeline_cards (\n'
          '  owner_id,\n'
          '  $taskListIdentityExpression,\n'
          '  $taskIdentityExpression\n'
          ')',
        ),
      );
      expect(
        migration,
        isNot(contains("nullif(btrim(google_task_list_id), '')")),
      );
      expect(migration, isNot(contains("nullif(btrim(google_task_id), '')")));
    },
  );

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

  test('repository loadWeek scopes rows to owner and visible week', () async {
    final gateway = _FakeSupabaseCalendarGateway();
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));

    expect(snapshot.threads.single.id, 'thread-1');
    expect(snapshot.cards.single.id, 'card-1');
    expect(gateway.loadedThreadsForOwner, 'owner-1');
    expect(gateway.loadedCardsForOwner, 'owner-1');
    expect(gateway.loadedDependenciesForOwner, 'owner-1');
    expect(gateway.loadedCardsStartsAt, '2026-05-18T00:00:00.000Z');
    expect(gateway.loadedCardsEndsBefore, '2026-05-25T00:00:00.000Z');
    expect(gateway.loadedOnlyVisibleThreads, isTrue);
    expect(gateway.loadedOnlyVisibleCards, isTrue);
  });

  test('repository loadWeek filters cards under hidden threads', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..cards['hidden-card'] = _cardRow(
        _existingCard().copyWith(id: 'hidden-card', threadId: 'hidden-thread'),
      );
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    final snapshot = await repository.loadWeek(DateTime.utc(2026, 5, 22));

    expect(snapshot.threads.map((thread) => thread.id), ['thread-1']);
    expect(snapshot.cards.map((card) => card.id), ['card-1']);
  });

  test(
    'repository loadArchive returns recoverable cards and threads',
    () async {
      final gateway = _FakeSupabaseCalendarGateway()
        ..cards['card-1'] = _cardRow(
          _existingCard().copyWith(
            archivedAt: DateTime.utc(2026, 6),
            archiveExpiresAt: DateTime.utc(2026, 7),
          ),
        )
        ..threads['thread-1'] = {
          ..._threadRow(),
          'archived_at': '2026-06-02T00:00:00.000Z',
          'archive_expires_at': '2026-07-02T00:00:00.000Z',
        };
      final repository = SupabaseCalendarRepository.withGateway(
        gateway,
        clock: () => DateTime.utc(2026, 6, 15),
      );

      final archive = await repository.loadArchive();

      expect(gateway.loadedArchiveCardsForOwner, 'owner-1');
      expect(gateway.loadedArchiveThreadsForOwner, 'owner-1');
      expect(gateway.loadedArchiveRecoverableAfter, '2026-06-15T00:00:00.000Z');
      expect(archive.cards.single.id, 'card-1');
      expect(archive.threads.single.id, 'thread-1');
    },
  );

  test('repository requires a signed-in user', () {
    final gateway = _FakeSupabaseCalendarGateway()..currentUserId = null;
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    expect(
      repository.loadWeek(DateTime.utc(2026, 5, 22)),
      throwsA(isA<StateError>()),
    );
  });

  test('create persists pending row before Google sync result', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncResponse = {
        'ok': true,
        'googleEventId': 'google-created-1',
        'updated': '2026-05-19T10:01:00.000Z',
      };
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    final created = await repository.createCard(_unsyncedCard());

    expect(gateway.insertedCards.single['sync_status'], 'pending');
    expect(gateway.insertedCards.single['sync_message'], 'create');
    expect(gateway.insertedCards.single['google_calendar_id'], 'primary');
    expect(gateway.syncBodies.single, {
      'operation': 'create',
      'card': {
        'id': 'card-new',
        'threadId': 'thread-1',
        'title': 'Supplier quote',
        'startsAt': '2026-05-19T10:00:00.000Z',
        'endsAt': '2026-05-19T11:00:00.000Z',
        'googleCalendarId': 'primary',
        'googleEventId': null,
      },
    });
    expect(gateway.updatedCards.last.row['sync_status'], 'synced');
    expect(gateway.updatedCards.last.row['sync_message'], isNull);
    expect(created.googleEventId, 'google-created-1');
    expect(created.syncStatus, isA<SyncedStatus>());
  });

  test('create persists failed sync message from function response', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncResponse = {'ok': false, 'errorMessage': 'Google quota exceeded'};
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    final created = await repository.createCard(_unsyncedCard());

    expect(gateway.updatedCards.last.row['sync_status'], 'failed');
    expect(
      gateway.updatedCards.last.row['sync_message'],
      'Google quota exceeded',
    );
    expect(
      created.syncStatus,
      isA<FailedSyncStatus>().having(
        (status) => status.message,
        'message',
        'Google quota exceeded',
      ),
    );
  });

  test('create persists failed sync message from function exception', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncError = const FunctionException(
        status: 503,
        details: {'errorMessage': 'Google temporarily unavailable'},
        reasonPhrase: 'Service Unavailable',
      );
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    final created = await repository.createCard(_unsyncedCard());

    expect(gateway.updatedCards.last.row['sync_status'], 'failed');
    expect(
      gateway.updatedCards.last.row['sync_message'],
      'Google temporarily unavailable',
    );
    expect(
      created.syncStatus,
      isA<FailedSyncStatus>().having(
        (status) => status.message,
        'message',
        'Google temporarily unavailable',
      ),
    );
  });

  test('create treats missing Google event id as failed sync', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncResponse = {'ok': true, 'updated': '2026-05-19T10:01:00.000Z'};
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    final created = await repository.createCard(_unsyncedCard());

    expect(gateway.updatedCards.last.row['sync_status'], 'failed');
    expect(
      created.syncStatus,
      isA<FailedSyncStatus>().having(
        (status) => status.message,
        'message',
        'Google Calendar response missing event id',
      ),
    );
  });

  test(
    'create compensates Google event when final local update fails',
    () async {
      final gateway = _FakeSupabaseCalendarGateway()
        ..syncResponse = {
          'ok': true,
          'googleEventId': 'google-created-1',
          'updated': '2026-05-19T10:01:00.000Z',
        }
        ..failUpdateCallNumber = 1;
      final repository = SupabaseCalendarRepository.withGateway(gateway);

      final created = await repository.createCard(_unsyncedCard());

      expect(gateway.syncBodies.map((body) => body['operation']), [
        'create',
        'delete',
      ]);
      expect(
        gateway.syncBodies.last['card']['googleEventId'],
        'google-created-1',
      );
      expect(gateway.updatedCards.last.row['google_event_id'], isNull);
      expect(gateway.updatedCards.last.row['sync_status'], 'failed');
      expect(
        gateway.updatedCards.last.row['sync_message'],
        'Local calendar update failed after Google create',
      );
      expect(created.googleEventId, isNull);
      expect(
        created.syncStatus,
        isA<FailedSyncStatus>().having(
          (status) => status.message,
          'message',
          'Local calendar update failed after Google create',
        ),
      );
    },
  );

  test(
    'create preserves Google event id when compensation delete fails',
    () async {
      final gateway = _FakeSupabaseCalendarGateway()
        ..syncResponses.addAll([
          {
            'ok': true,
            'googleEventId': 'google-created-1',
            'updated': '2026-05-19T10:01:00.000Z',
          },
          {'ok': false, 'errorMessage': 'Google delete denied'},
        ])
        ..failUpdateCallNumber = 1;
      final repository = SupabaseCalendarRepository.withGateway(gateway);

      final created = await repository.createCard(_unsyncedCard());

      expect(gateway.syncBodies.map((body) => body['operation']), [
        'create',
        'delete',
      ]);
      expect(
        gateway.updatedCards.last.row['google_event_id'],
        'google-created-1',
      );
      expect(
        gateway.updatedCards.last.row['sync_message'],
        'Local calendar update failed after Google create; cleanup failed: '
        'Google delete denied',
      );
      expect(created.googleEventId, 'google-created-1');
      expect(
        created.syncStatus,
        isA<FailedSyncStatus>().having(
          (status) => status.message,
          'message',
          'Local calendar update failed after Google create; cleanup failed: '
              'Google delete denied',
        ),
      );
    },
  );

  test('create surfaces recovery persistence failure', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncResponses.addAll([
        {
          'ok': true,
          'googleEventId': 'google-created-1',
          'updated': '2026-05-19T10:01:00.000Z',
        },
        {'ok': false, 'errorMessage': 'Google delete denied'},
      ])
      ..failUpdateCallNumbers.addAll({1, 2});
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    await expectLater(
      repository.createCard(_unsyncedCard()),
      throwsA(same(gateway.updateError)),
    );

    expect(gateway.syncBodies.map((body) => body['operation']), [
      'create',
      'delete',
    ]);
    expect(gateway.updatedCards, isEmpty);
  });

  test('update validates owner row before Google sync', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncResponse = {
        'ok': true,
        'googleEventId': 'google-existing-1',
        'updated': '2026-05-19T10:02:00.000Z',
      };
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    await repository.updateCard(_existingCard().copyWith(title: 'Updated'));

    expect(gateway.loadedCardIds, ['card-1']);
    expect(gateway.updatedCards.first.row['sync_status'], 'pending');
    expect(gateway.updatedCards.first.row['sync_message'], 'update');
    expect(
      gateway.syncBodies.single['card']['googleEventId'],
      'google-existing-1',
    );
    expect(gateway.updatedCards.last.row['sync_status'], 'synced');
  });

  test('delete failure preserves local row with failed status', () async {
    final gateway = _FakeSupabaseCalendarGateway()
      ..syncResponse = {'ok': false, 'errorMessage': 'Delete denied'};
    final repository = SupabaseCalendarRepository.withGateway(gateway);

    await repository.deleteCard('card-1');

    expect(gateway.deletedCards, isEmpty);
    expect(gateway.updatedCards.first.row['sync_status'], 'pending');
    expect(gateway.updatedCards.first.row['sync_message'], 'delete');
    expect(gateway.updatedCards.last.row['sync_status'], 'failed');
    expect(gateway.updatedCards.last.row['sync_message'], 'Delete denied');
  });

  test(
    'delete function exception preserves local row with failed status',
    () async {
      final gateway = _FakeSupabaseCalendarGateway()
        ..syncError = const FunctionException(
          status: 503,
          details: {'errorMessage': 'Delete temporarily unavailable'},
          reasonPhrase: 'Service Unavailable',
        );
      final repository = SupabaseCalendarRepository.withGateway(gateway);

      await repository.deleteCard('card-1');

      expect(gateway.deletedCards, isEmpty);
      expect(gateway.updatedCards.first.row['sync_status'], 'pending');
      expect(gateway.updatedCards.first.row['sync_message'], 'delete');
      expect(gateway.updatedCards.last.row['sync_status'], 'failed');
      expect(
        gateway.updatedCards.last.row['sync_message'],
        'Delete temporarily unavailable',
      );
    },
  );

  test(
    'archive card updates local archive columns without invoking Google sync',
    () async {
      final gateway = _FakeSupabaseCalendarGateway();
      final repository = SupabaseCalendarRepository.withGateway(
        gateway,
        clock: () => DateTime.utc(2026, 6),
      );

      await repository.archiveCard('card-1');

      expect(gateway.syncBodies, isEmpty);
      expect(
        gateway.updatedCards.single.row['archived_at'],
        '2026-06-01T00:00:00.000Z',
      );
      expect(
        gateway.updatedCards.single.row['archive_expires_at'],
        '2026-07-01T00:00:00.000Z',
      );
      expect(
        gateway.updatedCards.single.row['google_event_id'],
        'google-existing-1',
      );
    },
  );

  test(
    'restore card clears archive columns without invoking Google sync',
    () async {
      final gateway = _FakeSupabaseCalendarGateway()
        ..cards['card-1'] = _cardRow(
          _existingCard().copyWith(
            archivedAt: DateTime.utc(2026, 6),
            archiveExpiresAt: DateTime.utc(2026, 7),
          ),
        );
      final repository = SupabaseCalendarRepository.withGateway(gateway);

      await repository.restoreCard('card-1');

      expect(gateway.syncBodies, isEmpty);
      expect(gateway.updatedCards.single.row['archived_at'], isNull);
      expect(gateway.updatedCards.single.row['archive_expires_at'], isNull);
      expect(
        gateway.updatedCards.single.row['google_event_id'],
        'google-existing-1',
      );
    },
  );

  test(
    'delete card forever deletes local row without invoking Google sync',
    () async {
      final gateway = _FakeSupabaseCalendarGateway();
      final repository = SupabaseCalendarRepository.withGateway(gateway);

      await repository.deleteCardForever('card-1');

      expect(gateway.syncBodies, isEmpty);
      expect(gateway.deletedCards, ['card-1']);
    },
  );

  test('archive and restore thread update local archive columns', () async {
    final gateway = _FakeSupabaseCalendarGateway();
    final repository = SupabaseCalendarRepository.withGateway(
      gateway,
      clock: () => DateTime.utc(2026, 6),
    );

    await repository.archiveThread('thread-1');
    await repository.restoreThread('thread-1');

    expect(gateway.syncBodies, isEmpty);
    expect(
      gateway.updatedThreads.first.row['archived_at'],
      '2026-06-01T00:00:00.000Z',
    );
    expect(
      gateway.updatedThreads.first.row['archive_expires_at'],
      '2026-07-01T00:00:00.000Z',
    );
    expect(gateway.updatedThreads.last.row['archived_at'], isNull);
    expect(gateway.updatedThreads.last.row['archive_expires_at'], isNull);
  });

  test(
    'delete thread forever deletes local thread without invoking Google sync',
    () async {
      final gateway = _FakeSupabaseCalendarGateway();
      final repository = SupabaseCalendarRepository.withGateway(gateway);

      await repository.deleteThreadForever('thread-1');

      expect(gateway.syncBodies, isEmpty);
      expect(gateway.deletedThreads, ['thread-1']);
    },
  );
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

TimelineCard _unsyncedCard() {
  return TimelineCard(
    id: 'card-new',
    threadId: 'thread-1',
    title: 'Supplier quote',
    kind: TimelineCardKind.event,
    start: DateTime.utc(2026, 5, 19, 10),
    end: DateTime.utc(2026, 5, 19, 11),
    syncStatus: const SyncStatus.synced(),
  );
}

TimelineCard _existingCard() {
  return TimelineCard(
    id: 'card-1',
    threadId: 'thread-1',
    title: 'Supplier quote',
    kind: TimelineCardKind.event,
    start: DateTime.utc(2026, 5, 19, 10),
    end: DateTime.utc(2026, 5, 19, 11),
    googleCalendarId: 'primary',
    googleEventId: 'google-existing-1',
    syncStatus: const SyncStatus.synced(),
  );
}

Map<String, dynamic> _threadRow() {
  return {
    'id': 'thread-1',
    'name': 'Wheat export',
    'thread_group': 'Company work',
    'color': '#7C3AED',
  };
}

Map<String, dynamic> _cardRow(TimelineCard card) {
  return SupabaseCalendarMapper.cardToRow(card, 'owner-1');
}

final class _UpdatedCardCall {
  const _UpdatedCardCall({
    required this.id,
    required this.ownerId,
    required this.row,
  });

  final String id;
  final String ownerId;
  final Map<String, dynamic> row;
}

final class _UpdatedThreadCall {
  const _UpdatedThreadCall({
    required this.id,
    required this.ownerId,
    required this.row,
  });

  final String id;
  final String ownerId;
  final Map<String, dynamic> row;
}

final class _FakeSupabaseCalendarGateway implements SupabaseCalendarGateway {
  _FakeSupabaseCalendarGateway() {
    threads['thread-1'] = _threadRow();
    cards['card-1'] = _cardRow(_existingCard());
  }

  @override
  String? currentUserId = 'owner-1';

  Object? syncResponse = {
    'ok': true,
    'googleEventId': 'google-existing-1',
    'updated': '2026-05-19T10:01:00.000Z',
  };
  final syncResponses = <Object?>[];
  Object? syncError;
  int? failUpdateCallNumber;
  final failUpdateCallNumbers = <int>{};
  Object updateError = StateError('local update failed');

  final threads = <String, Map<String, dynamic>>{};
  final cards = <String, Map<String, dynamic>>{};
  final insertedCards = <Map<String, dynamic>>[];
  final updatedCards = <_UpdatedCardCall>[];
  final updatedThreads = <_UpdatedThreadCall>[];
  final deletedCards = <String>[];
  final deletedThreads = <String>[];
  final syncBodies = <Map<String, dynamic>>[];
  final loadedCardIds = <String>[];
  var _updateCallCount = 0;

  String? loadedThreadsForOwner;
  bool? loadedOnlyVisibleThreads;
  String? loadedCardsForOwner;
  String? loadedCardsStartsAt;
  String? loadedCardsEndsBefore;
  bool? loadedOnlyVisibleCards;
  String? loadedDependenciesForOwner;
  String? loadedArchiveCardsForOwner;
  String? loadedArchiveThreadsForOwner;
  String? loadedArchiveRecoverableAfter;

  @override
  Future<List<Map<String, dynamic>>> loadThreadRows(
    String ownerId, {
    required bool onlyVisible,
  }) async {
    loadedThreadsForOwner = ownerId;
    loadedOnlyVisibleThreads = onlyVisible;
    return [
      for (final row in threads.values)
        if (!onlyVisible || row['archived_at'] == null)
          Map<String, dynamic>.from(row),
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> loadCardRows({
    required String ownerId,
    required String startsAt,
    required String endsBefore,
    required bool onlyVisible,
  }) async {
    loadedCardsForOwner = ownerId;
    loadedCardsStartsAt = startsAt;
    loadedCardsEndsBefore = endsBefore;
    loadedOnlyVisibleCards = onlyVisible;
    return [
      for (final row in cards.values)
        if (!onlyVisible || row['archived_at'] == null)
          Map<String, dynamic>.from(row),
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> loadArchivedCardRows({
    required String ownerId,
    required String recoverableAfter,
  }) async {
    loadedArchiveCardsForOwner = ownerId;
    loadedArchiveRecoverableAfter = recoverableAfter;
    return [
      for (final row in cards.values)
        if (_isRecoverable(row, recoverableAfter))
          Map<String, dynamic>.from(row),
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> loadArchivedThreadRows({
    required String ownerId,
    required String recoverableAfter,
  }) async {
    loadedArchiveThreadsForOwner = ownerId;
    loadedArchiveRecoverableAfter = recoverableAfter;
    return [
      for (final row in threads.values)
        if (_isRecoverable(row, recoverableAfter))
          Map<String, dynamic>.from(row),
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> loadDependencyRows(String ownerId) async {
    loadedDependenciesForOwner = ownerId;
    return const [];
  }

  @override
  Future<Map<String, dynamic>> loadCard({
    required String cardId,
    required String ownerId,
  }) async {
    loadedCardIds.add(cardId);
    return Map<String, dynamic>.from(cards[cardId]!);
  }

  @override
  Future<Map<String, dynamic>> loadThread({
    required String threadId,
    required String ownerId,
  }) async {
    return Map<String, dynamic>.from(threads[threadId]!);
  }

  @override
  Future<Map<String, dynamic>> insertCard(Map<String, dynamic> row) async {
    final stored = Map<String, dynamic>.from(row);
    insertedCards.add(stored);
    cards[stored['id'] as String] = stored;
    return Map<String, dynamic>.from(stored);
  }

  @override
  Future<Map<String, dynamic>> updateCard({
    required String id,
    required String ownerId,
    required Map<String, dynamic> row,
  }) async {
    _updateCallCount += 1;
    if (_updateCallCount == failUpdateCallNumber ||
        failUpdateCallNumbers.contains(_updateCallCount)) {
      throw updateError;
    }
    final stored = Map<String, dynamic>.from(row);
    updatedCards.add(_UpdatedCardCall(id: id, ownerId: ownerId, row: stored));
    cards[id] = stored;
    return Map<String, dynamic>.from(stored);
  }

  @override
  Future<void> deleteCard({required String id, required String ownerId}) async {
    deletedCards.add(id);
    cards.remove(id);
  }

  @override
  Future<Map<String, dynamic>> updateThread({
    required String id,
    required String ownerId,
    required Map<String, dynamic> row,
  }) async {
    final update = Map<String, dynamic>.from(row);
    updatedThreads.add(
      _UpdatedThreadCall(id: id, ownerId: ownerId, row: update),
    );
    final stored = {...threads[id]!, ...update};
    threads[id] = stored;
    return Map<String, dynamic>.from(stored);
  }

  @override
  Future<void> deleteThread({
    required String id,
    required String ownerId,
  }) async {
    deletedThreads.add(id);
    threads.remove(id);
  }

  @override
  Future<Object?> invokeFunction(
    String name, {
    required Map<String, dynamic> body,
  }) async {
    syncBodies.add(Map<String, dynamic>.from(body));
    final error = syncError;
    if (error != null) {
      throw error;
    }
    if (syncResponses.isNotEmpty) {
      return syncResponses.removeAt(0);
    }
    return syncResponse;
  }

  bool _isRecoverable(Map<String, dynamic> row, String recoverableAfter) {
    final archivedAt = row['archived_at'];
    final archiveExpiresAt = row['archive_expires_at'];
    if (archivedAt == null || archiveExpiresAt == null) {
      return false;
    }
    return DateTime.parse(
      archiveExpiresAt as String,
    ).isAfter(DateTime.parse(recoverableAfter));
  }
}
