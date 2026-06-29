import 'dart:ui' show Color;

import 'package:supabase/supabase.dart';
import 'package:uuid/uuid.dart';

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
      archivedAt: _dateTimeOrNull(row['archived_at']),
      archiveExpiresAt: _dateTimeOrNull(row['archive_expires_at']),
    );
  }

  static TimelineCard cardFromRow(Map<String, dynamic> row) {
    final googleTaskListId = _trimmedOrNull(
      row['google_task_list_id'] as String?,
    );
    final googleTaskId = _trimmedOrNull(row['google_task_id'] as String?);
    final hasGoogleTaskIdentity =
        googleTaskListId != null && googleTaskId != null;

    return TimelineCard(
      id: row['id'] as String,
      threadId: row['thread_id'] as String,
      title: row['title'] as String,
      notes: row['notes'] as String?,
      kind: TimelineCardKind.values.byName(row['kind'] as String),
      start: DateTime.parse(row['starts_at'] as String).toUtc(),
      end: DateTime.parse(row['ends_at'] as String).toUtc(),
      syncStatus: _syncStatus(
        row['sync_status'] as String,
        row['sync_message'] as String?,
      ),
      googleCalendarId: row['google_calendar_id'] as String?,
      googleEventId: row['google_event_id'] as String?,
      googleTaskListId: hasGoogleTaskIdentity ? googleTaskListId : null,
      googleTaskId: hasGoogleTaskIdentity ? googleTaskId : null,
      googleTaskStatus: GoogleTaskStatus.fromName(
        row['google_task_status'] as String?,
      ),
      googleTaskCompletedAt: _dateTimeOrNull(row['google_task_completed_at']),
      archivedAt: _dateTimeOrNull(row['archived_at']),
      archiveExpiresAt: _dateTimeOrNull(row['archive_expires_at']),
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
    final googleTaskListId = _trimmedOrNull(card.googleTaskListId);
    final googleTaskId = _trimmedOrNull(card.googleTaskId);
    final hasGoogleTaskIdentity =
        googleTaskListId != null && googleTaskId != null;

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
      'sync_message': _syncStatusMessage(card.syncStatus),
      'google_calendar_id': card.googleCalendarId,
      'google_event_id': card.googleEventId,
      'google_task_list_id': hasGoogleTaskIdentity ? googleTaskListId : null,
      'google_task_id': hasGoogleTaskIdentity ? googleTaskId : null,
      'google_task_status': hasGoogleTaskIdentity
          ? card.googleTaskStatus?.name
          : null,
      'google_task_completed_at': hasGoogleTaskIdentity
          ? _dateTimeToRow(card.googleTaskCompletedAt)
          : null,
      'archived_at': _dateTimeToRow(card.archivedAt),
      'archive_expires_at': _dateTimeToRow(card.archiveExpiresAt),
    };
  }

  static Map<String, dynamic> threadArchiveToRow(CalendarThread thread) {
    return {
      'archived_at': _dateTimeToRow(thread.archivedAt),
      'archive_expires_at': _dateTimeToRow(thread.archiveExpiresAt),
    };
  }

  static SyncStatus _syncStatus(String value, String? message) {
    return switch (value) {
      'synced' => const SyncStatus.synced(),
      'pending' => SyncStatus.pending(_messageOr(message, 'remote write')),
      'failed' => SyncStatus.failed(_messageOr(message, 'Sync failed')),
      'conflict' => SyncStatus.conflict(
        _messageOr(message, 'Conflict needs review'),
      ),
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

  static String? _syncStatusMessage(SyncStatus status) {
    return switch (status) {
      PendingSyncStatus(:final operation) => operation,
      FailedSyncStatus(:final message) => message,
      ConflictSyncStatus(:final message) => message,
      SyncedStatus() => null,
    };
  }

  static String _messageOr(String? value, String fallback) {
    final message = value?.trim();
    return message == null || message.isEmpty ? fallback : message;
  }

  static DateTime? _dateTimeOrNull(Object? value) {
    if (value == null) {
      return null;
    }
    return DateTime.parse(value as String).toUtc();
  }

  static String? _dateTimeToRow(DateTime? value) {
    return value?.toUtc().toIso8601String();
  }

  static String? _trimmedOrNull(String? value) {
    if (value == null) {
      return null;
    }

    var start = 0;
    var end = value.length;
    while (start < end && _isSqlIdentityWhitespace(value.codeUnitAt(start))) {
      start += 1;
    }
    while (end > start && _isSqlIdentityWhitespace(value.codeUnitAt(end - 1))) {
      end -= 1;
    }

    return start == end ? null : value.substring(start, end);
  }

  static bool _isSqlIdentityWhitespace(int codeUnit) {
    return codeUnit == 0x20 || (codeUnit >= 0x09 && codeUnit <= 0x0d);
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
  SupabaseCalendarRepository(SupabaseClient client)
    : this.withGateway(SupabaseCalendarClientGateway(client));

  SupabaseCalendarRepository.withGateway(this._gateway, {ArchiveClock? clock})
    : _clock = clock ?? DateTime.now;

  static const _calendarSyncFunctionName = 'calendar-sync';
  static const _tasksSyncFunctionName = 'tasks-sync';
  static const _primaryCalendarId = 'primary';
  static const _defaultTaskListId = '@default';
  static const _importedGoogleThreadName = 'Google';
  static const _importedGoogleThreadGroup = 'Imported';
  static const _importedGoogleThreadColor = '#4285F4';
  static const _googleWriteFailureMessage = 'Google Calendar write failed';
  static const _tasksWriteFailureMessage = 'Google Tasks write failed';
  static const _missingGoogleEventIdMessage =
      'Google Calendar response missing event id';
  static const _missingGoogleTaskIdMessage =
      'Google Tasks response missing task id';
  static const _createRecoveryFailureMessage =
      'Local calendar update failed after Google create';
  static const _importRange = Duration(days: 365);
  static const _uuid = Uuid();

  final SupabaseCalendarGateway _gateway;
  final ArchiveClock _clock;

  String get _ownerId {
    final userId = _gateway.currentUserId;
    if (userId == null) {
      throw StateError(
        'Google sign-in is required before calendar data can sync.',
      );
    }
    return userId;
  }

  @override
  Future<CalendarSnapshot> loadWeek(DateTime visibleDate) async {
    final ownerId = _ownerId;
    final weekStart = _weekStart(visibleDate);
    final weekEnd = weekStart.add(const Duration(days: 7));
    final startFilter = weekStart.toIso8601String();
    final endFilter = weekEnd.toIso8601String();

    final threadRows = await _gateway.loadThreadRows(
      ownerId,
      onlyVisible: true,
    );
    final cardRows = await _gateway.loadCardRows(
      ownerId: ownerId,
      startsAt: startFilter,
      endsBefore: endFilter,
      onlyVisible: true,
    );
    final dependencyRows = await _gateway.loadDependencyRows(ownerId);
    final threads = threadRows
        .map(SupabaseCalendarMapper.threadFromRow)
        .toList();
    final visibleThreadIds = threads.map((thread) => thread.id).toSet();
    final cards = cardRows
        .map(SupabaseCalendarMapper.cardFromRow)
        .where((card) => visibleThreadIds.contains(card.threadId))
        .toList();
    final visibleCardIds = cards.map((card) => card.id).toSet();
    final dependencies = dependencyRows
        .map(SupabaseCalendarMapper.dependencyFromRow)
        .where(
          (dependency) =>
              visibleCardIds.contains(dependency.sourceCardId) &&
              visibleCardIds.contains(dependency.targetCardId),
        )
        .toList();

    return CalendarSnapshot(
      visibleDate: visibleDate,
      threads: List.unmodifiable(threads),
      cards: List.unmodifiable(cards),
      dependencies: List.unmodifiable(dependencies),
    );
  }

  @override
  Future<CalendarArchiveSnapshot> loadArchive() async {
    final ownerId = _ownerId;
    final recoverableAfter = _clock().toUtc().toIso8601String();
    final cardRows = await _gateway.loadArchivedCardRows(
      ownerId: ownerId,
      recoverableAfter: recoverableAfter,
    );
    final threadRows = await _gateway.loadArchivedThreadRows(
      ownerId: ownerId,
      recoverableAfter: recoverableAfter,
    );

    return CalendarArchiveSnapshot(
      cards: List.unmodifiable(
        cardRows.map(SupabaseCalendarMapper.cardFromRow),
      ),
      threads: List.unmodifiable(
        threadRows.map(SupabaseCalendarMapper.threadFromRow),
      ),
    );
  }

  @override
  Future<TimelineCard> createCard(TimelineCard card) async {
    final ownerId = _ownerId;
    final pendingCard = _pendingCreateCard(card);
    final insertedRow = await _gateway.insertCard(
      SupabaseCalendarMapper.cardToRow(pendingCard, ownerId),
    );
    final insertedCard = SupabaseCalendarMapper.cardFromRow(insertedRow);
    final syncedCard = await _writeRemote(
      operation: 'create',
      card: insertedCard,
    );
    try {
      final row = await _gateway.updateCard(
        id: insertedCard.id,
        ownerId: ownerId,
        row: SupabaseCalendarMapper.cardToRow(syncedCard, ownerId),
      );
      return SupabaseCalendarMapper.cardFromRow(row);
    } catch (_) {
      return _recoverFailedCreate(
        ownerId: ownerId,
        insertedCard: insertedCard,
        syncedCard: syncedCard,
      );
    }
  }

  @override
  Future<TimelineCard> updateCard(TimelineCard card) async {
    final ownerId = _ownerId;
    final existingCard = await _loadCard(cardId: card.id, ownerId: ownerId);
    final pendingCard = _pendingUpdateCard(card, existingCard);
    await _gateway.updateCard(
      id: pendingCard.id,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(pendingCard, ownerId),
    );
    final syncedCard = await _writeRemote(
      operation: 'update',
      card: pendingCard,
    );
    final row = await _gateway.updateCard(
      id: syncedCard.id,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(syncedCard, ownerId),
    );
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
    if (_hasRemoteIdentity(card)) {
      final pendingCard = card.copyWith(
        syncStatus: const SyncStatus.pending('delete'),
      );
      await _gateway.updateCard(
        id: cardId,
        ownerId: ownerId,
        row: SupabaseCalendarMapper.cardToRow(pendingCard, ownerId),
      );
      final syncedCard = await _writeRemote(
        operation: 'delete',
        card: pendingCard,
      );
      if (syncedCard.syncStatus.isFailed) {
        await _gateway.updateCard(
          id: cardId,
          ownerId: ownerId,
          row: SupabaseCalendarMapper.cardToRow(syncedCard, ownerId),
        );
        return;
      }
    }
    await _gateway.deleteCard(id: cardId, ownerId: ownerId);
  }

  @override
  Future<void> refreshGoogle() async {
    final ownerId = _ownerId;
    final now = _clock().toUtc();
    final rangeStart = now.subtract(_importRange);
    final rangeEnd = now.add(_importRange);

    final calendarData = await _gateway.invokeFunction(
      _calendarSyncFunctionName,
      body: {
        'operation': 'import',
        'startsAt': rangeStart.toIso8601String(),
        'endsAt': rangeEnd.toIso8601String(),
      },
    );
    await _importCalendarEvents(ownerId: ownerId, data: calendarData);

    final tasksData = await _gateway.invokeFunction(
      _tasksSyncFunctionName,
      body: {
        'operation': 'import',
        'dueMin': _dateOnly(rangeStart),
        'dueMax': _dateOnly(rangeEnd),
      },
    );
    await _importGoogleTasks(ownerId: ownerId, data: tasksData);
  }

  @override
  Future<void> completeCard(String cardId, {required bool isCompleted}) async {
    final ownerId = _ownerId;
    final card = await _loadCard(cardId: cardId, ownerId: ownerId);
    if (card.kind != TimelineCardKind.task) {
      return;
    }

    final pendingCard =
        (isCompleted
                ? card.completedTask(_clock().toUtc())
                : card.reopenedTask())
            .copyWith(
              syncStatus: SyncStatus.pending(
                isCompleted ? 'complete' : 'reopen',
              ),
            );
    await _gateway.updateCard(
      id: cardId,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(pendingCard, ownerId),
    );
    final syncedCard = await _writeGoogleTask(
      operation: 'complete',
      card: pendingCard,
    );
    await _gateway.updateCard(
      id: cardId,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(syncedCard, ownerId),
    );
  }

  @override
  Future<void> archiveCard(String cardId) async {
    final ownerId = _ownerId;
    final card = await _loadCard(cardId: cardId, ownerId: ownerId);
    final archivedAt = _clock().toUtc();
    final archivedCard = card.copyWith(
      archivedAt: archivedAt,
      archiveExpiresAt: _archiveExpiresAt(archivedAt),
    );
    await _gateway.updateCard(
      id: cardId,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(archivedCard, ownerId),
    );
  }

  @override
  Future<void> restoreCard(String cardId) async {
    final ownerId = _ownerId;
    final card = await _loadCard(cardId: cardId, ownerId: ownerId);
    final restoredCard = card.copyWith(
      archivedAt: null,
      archiveExpiresAt: null,
    );
    await _gateway.updateCard(
      id: cardId,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(restoredCard, ownerId),
    );
  }

  @override
  Future<void> deleteCardForever(String cardId) async {
    await _gateway.deleteCard(id: cardId, ownerId: _ownerId);
  }

  @override
  Future<void> archiveThread(String threadId) async {
    final ownerId = _ownerId;
    final thread = await _loadThread(threadId: threadId, ownerId: ownerId);
    final archivedAt = _clock().toUtc();
    final archivedThread = thread.copyWith(
      archivedAt: archivedAt,
      archiveExpiresAt: _archiveExpiresAt(archivedAt),
    );
    await _gateway.updateThread(
      id: threadId,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.threadArchiveToRow(archivedThread),
    );
  }

  @override
  Future<void> restoreThread(String threadId) async {
    final ownerId = _ownerId;
    final thread = await _loadThread(threadId: threadId, ownerId: ownerId);
    final restoredThread = thread.copyWith(
      archivedAt: null,
      archiveExpiresAt: null,
    );
    await _gateway.updateThread(
      id: threadId,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.threadArchiveToRow(restoredThread),
    );
  }

  @override
  Future<void> deleteThreadForever(String threadId) async {
    await _gateway.deleteThread(id: threadId, ownerId: _ownerId);
  }

  Future<TimelineCard> _loadCard({
    required String cardId,
    required String ownerId,
  }) async {
    final row = await _gateway.loadCard(cardId: cardId, ownerId: ownerId);
    return SupabaseCalendarMapper.cardFromRow(row);
  }

  Future<CalendarThread> _loadThread({
    required String threadId,
    required String ownerId,
  }) async {
    final row = await _gateway.loadThread(threadId: threadId, ownerId: ownerId);
    return SupabaseCalendarMapper.threadFromRow(row);
  }

  TimelineCard _pendingCreateCard(TimelineCard card) {
    if (card.kind == TimelineCardKind.task) {
      return card.copyWith(
        googleTaskListId: card.googleTaskListId ?? _defaultTaskListId,
        googleTaskStatus: card.googleTaskStatus ?? GoogleTaskStatus.needsAction,
        syncStatus: const SyncStatus.pending('create'),
      );
    }
    return card.copyWith(
      googleCalendarId: card.googleCalendarId ?? _primaryCalendarId,
      syncStatus: const SyncStatus.pending('create'),
    );
  }

  TimelineCard _pendingUpdateCard(
    TimelineCard card,
    TimelineCard existingCard,
  ) {
    if (card.kind == TimelineCardKind.task) {
      return card.copyWith(
        googleTaskListId:
            card.googleTaskListId ??
            existingCard.googleTaskListId ??
            _defaultTaskListId,
        googleTaskId: card.googleTaskId ?? existingCard.googleTaskId,
        googleTaskStatus:
            card.googleTaskStatus ??
            existingCard.googleTaskStatus ??
            GoogleTaskStatus.needsAction,
        googleTaskCompletedAt:
            card.googleTaskCompletedAt ?? existingCard.googleTaskCompletedAt,
        syncStatus: const SyncStatus.pending('update'),
      );
    }
    return card.copyWith(
      googleCalendarId: card.googleCalendarId ?? existingCard.googleCalendarId,
      googleEventId: card.googleEventId ?? existingCard.googleEventId,
      syncStatus: const SyncStatus.pending('update'),
    );
  }

  Future<void> _importCalendarEvents({
    required String ownerId,
    required Object? data,
  }) async {
    if (data is! Map) {
      throw StateError('Google Calendar refresh failed');
    }
    if (data['ok'] != true) {
      throw StateError(
        _importFailureMessage(data, 'Google Calendar refresh failed'),
      );
    }
    final events = data['events'];
    if (events is! List) {
      throw StateError('Google Calendar refresh failed');
    }

    CalendarThread? importedThread;
    for (final item in events) {
      if (item is! Map) {
        continue;
      }
      final googleCalendarId = _stringOrNull(item['googleCalendarId']);
      final googleEventId = _stringOrNull(item['googleEventId']);
      if (googleCalendarId == null || googleEventId == null) {
        continue;
      }

      final existingRow = await _gateway.loadCardByGoogleEvent(
        ownerId: ownerId,
        googleCalendarId: googleCalendarId,
        googleEventId: googleEventId,
      );
      if (item['status'] == 'cancelled') {
        if (existingRow != null) {
          await _gateway.deleteCard(
            id: existingRow['id'] as String,
            ownerId: ownerId,
          );
        }
        continue;
      }

      final title = _stringOrNull(item['title']);
      final startsAt = _dateTimeOrNull(item['startsAt']);
      final endsAt = _dateTimeOrNull(item['endsAt']);
      if (title == null || startsAt == null || endsAt == null) {
        continue;
      }
      final existingCard = existingRow == null
          ? null
          : SupabaseCalendarMapper.cardFromRow(existingRow);
      final threadId =
          existingCard?.threadId ??
          (importedThread ??= await _loadImportedGoogleThread(ownerId)).id;
      final card = TimelineCard(
        id: existingCard?.id ?? _uuid.v4(),
        threadId: threadId,
        title: title,
        notes: _optionalString(item['notes']),
        kind: TimelineCardKind.event,
        start: startsAt,
        end: endsAt,
        syncStatus: const SyncStatus.synced(),
        googleCalendarId: googleCalendarId,
        googleEventId: googleEventId,
        archivedAt: existingCard?.archivedAt,
        archiveExpiresAt: existingCard?.archiveExpiresAt,
      );
      await _upsertImportedCard(
        ownerId: ownerId,
        card: card,
        existingCard: existingCard,
      );
    }
  }

  Future<void> _importGoogleTasks({
    required String ownerId,
    required Object? data,
  }) async {
    if (data is! Map) {
      throw StateError('Google Tasks refresh failed');
    }
    if (data['ok'] != true) {
      throw StateError(
        _importFailureMessage(data, 'Google Tasks refresh failed'),
      );
    }
    final tasks = data['tasks'];
    if (tasks is! List) {
      throw StateError('Google Tasks refresh failed');
    }

    CalendarThread? importedThread;
    for (final item in tasks) {
      if (item is! Map) {
        continue;
      }
      final googleTaskListId = _stringOrNull(item['googleTaskListId']);
      final googleTaskId = _stringOrNull(item['googleTaskId']);
      if (googleTaskListId == null || googleTaskId == null) {
        continue;
      }

      final existingRow = await _gateway.loadCardByGoogleTask(
        ownerId: ownerId,
        googleTaskListId: googleTaskListId,
        googleTaskId: googleTaskId,
      );
      if (item['deleted'] == true) {
        if (existingRow != null) {
          await _gateway.deleteCard(
            id: existingRow['id'] as String,
            ownerId: ownerId,
          );
        }
        continue;
      }

      final title = _taskImportTitle(item['title']);
      final status = _googleTaskStatusOrNull(item['status']);
      if (title == null || status == null) {
        continue;
      }
      final existingCard = existingRow == null
          ? null
          : SupabaseCalendarMapper.cardFromRow(existingRow);
      final start = _taskStart(item['dueDate'], existingCard, _clock().toUtc());
      final end = _taskEnd(start, existingCard);
      final threadId =
          existingCard?.threadId ??
          (importedThread ??= await _loadImportedGoogleThread(ownerId)).id;
      final card = TimelineCard(
        id: existingCard?.id ?? _uuid.v4(),
        threadId: threadId,
        title: title,
        notes: _optionalString(item['notes']),
        kind: TimelineCardKind.task,
        start: start,
        end: end,
        syncStatus: const SyncStatus.synced(),
        googleTaskListId: googleTaskListId,
        googleTaskId: googleTaskId,
        googleTaskStatus: status,
        googleTaskCompletedAt: _dateTimeOrNull(item['completed']),
        archivedAt: existingCard?.archivedAt,
        archiveExpiresAt: existingCard?.archiveExpiresAt,
      );
      await _upsertImportedCard(
        ownerId: ownerId,
        card: card,
        existingCard: existingCard,
      );
    }
  }

  Future<CalendarThread> _loadImportedGoogleThread(String ownerId) async {
    final row = await _gateway.upsertImportedGoogleThread(
      ownerId: ownerId,
      row: {
        'id': _uuid.v4(),
        'owner_id': ownerId,
        'name': _importedGoogleThreadName,
        'thread_group': _importedGoogleThreadGroup,
        'color': _importedGoogleThreadColor,
      },
    );
    return SupabaseCalendarMapper.threadFromRow(row);
  }

  Future<void> _upsertImportedCard({
    required String ownerId,
    required TimelineCard card,
    required TimelineCard? existingCard,
  }) async {
    final row = SupabaseCalendarMapper.cardToRow(card, ownerId);
    if (existingCard == null) {
      await _gateway.insertCard(row);
      return;
    }
    await _gateway.updateCard(id: card.id, ownerId: ownerId, row: row);
  }

  Future<TimelineCard> _writeRemote({
    required String operation,
    required TimelineCard card,
  }) {
    if (card.kind == TimelineCardKind.task) {
      return _writeGoogleTask(operation: operation, card: card);
    }
    return _writeGoogleCalendar(operation: operation, card: card);
  }

  Future<TimelineCard> _writeGoogleCalendar({
    required String operation,
    required TimelineCard card,
  }) async {
    final Object? data;
    try {
      data = await _gateway.invokeFunction(
        _calendarSyncFunctionName,
        body: {'operation': operation, 'card': _calendarSyncCard(card)},
      );
    } on FunctionException catch (error) {
      return card.copyWith(
        syncStatus: SyncStatus.failed(
          _messageFrom(error, _googleWriteFailureMessage),
        ),
      );
    } catch (_) {
      return card.copyWith(
        syncStatus: const SyncStatus.failed(_googleWriteFailureMessage),
      );
    }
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
    if (_requiresGoogleEventId(operation) &&
        (googleEventId is! String || googleEventId.trim().isEmpty)) {
      return card.copyWith(
        syncStatus: const SyncStatus.failed(_missingGoogleEventIdMessage),
      );
    }

    return card.copyWith(
      googleEventId: googleEventId is String && googleEventId.trim().isNotEmpty
          ? googleEventId.trim()
          : card.googleEventId,
      syncStatus: const SyncStatus.synced(),
    );
  }

  Future<TimelineCard> _writeGoogleTask({
    required String operation,
    required TimelineCard card,
  }) async {
    final Object? data;
    try {
      data = await _gateway.invokeFunction(
        _tasksSyncFunctionName,
        body: {'operation': operation, 'task': _tasksSyncTask(card)},
      );
    } on FunctionException catch (error) {
      return card.copyWith(
        syncStatus: SyncStatus.failed(
          _messageFrom(error, _tasksWriteFailureMessage),
        ),
      );
    } catch (_) {
      return card.copyWith(
        syncStatus: const SyncStatus.failed(_tasksWriteFailureMessage),
      );
    }
    if (data is! Map || data['ok'] != true) {
      final message = data is Map ? data['errorMessage'] : null;
      return card.copyWith(
        syncStatus: SyncStatus.failed(
          message is String && message.isNotEmpty
              ? message
              : _tasksWriteFailureMessage,
        ),
      );
    }

    final googleTaskId = data['googleTaskId'];
    if (_requiresGoogleTaskId(operation) &&
        (googleTaskId is! String || googleTaskId.trim().isEmpty)) {
      return card.copyWith(
        syncStatus: const SyncStatus.failed(_missingGoogleTaskIdMessage),
      );
    }

    return card.copyWith(
      googleTaskListId: card.googleTaskListId ?? _defaultTaskListId,
      googleTaskId: googleTaskId is String && googleTaskId.trim().isNotEmpty
          ? googleTaskId.trim()
          : card.googleTaskId,
      googleTaskStatus: card.googleTaskStatus ?? GoogleTaskStatus.needsAction,
      syncStatus: const SyncStatus.synced(),
    );
  }

  Future<TimelineCard> _recoverFailedCreate({
    required String ownerId,
    required TimelineCard insertedCard,
    required TimelineCard syncedCard,
  }) async {
    var message = _createRecoveryFailureMessage;
    var recoveredCard = syncedCard;
    if (!syncedCard.syncStatus.isFailed && _hasRemoteIdentity(syncedCard)) {
      final cleanupCard = await _writeRemote(
        operation: 'delete',
        card: syncedCard,
      );
      if (cleanupCard.syncStatus case FailedSyncStatus(
        message: final cleanupMessage,
      )) {
        message =
            '$_createRecoveryFailureMessage; cleanup failed: $cleanupMessage';
      } else {
        recoveredCard = syncedCard.kind == TimelineCardKind.task
            ? syncedCard.copyWith(googleTaskId: null)
            : syncedCard.copyWith(googleEventId: null);
      }
    }

    final failedCard = insertedCard.copyWith(
      googleEventId: recoveredCard.googleEventId,
      googleTaskListId: recoveredCard.googleTaskListId,
      googleTaskId: recoveredCard.googleTaskId,
      googleTaskStatus: recoveredCard.googleTaskStatus,
      googleTaskCompletedAt: recoveredCard.googleTaskCompletedAt,
      syncStatus: SyncStatus.failed(message),
    );
    final row = await _gateway.updateCard(
      id: insertedCard.id,
      ownerId: ownerId,
      row: SupabaseCalendarMapper.cardToRow(failedCard, ownerId),
    );
    return SupabaseCalendarMapper.cardFromRow(row);
  }

  Map<String, dynamic> _calendarSyncCard(TimelineCard card) {
    return {
      'id': card.id,
      'threadId': card.threadId,
      'title': card.title,
      'notes': card.notes,
      'startsAt': card.start.toUtc().toIso8601String(),
      'endsAt': card.end.toUtc().toIso8601String(),
      'googleCalendarId': card.googleCalendarId ?? _primaryCalendarId,
      'googleEventId': card.googleEventId,
    };
  }

  Map<String, dynamic> _tasksSyncTask(TimelineCard card) {
    return {
      'id': card.id,
      'title': card.title,
      'notes': card.notes,
      'dueDate': _dateOnly(card.start),
      'googleTaskListId': card.googleTaskListId ?? _defaultTaskListId,
      'googleTaskId': card.googleTaskId,
      'status': (card.googleTaskStatus ?? GoogleTaskStatus.needsAction).name,
      'completed': card.googleTaskCompletedAt?.toUtc().toIso8601String(),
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

  static DateTime _archiveExpiresAt(DateTime archivedAt) {
    return archivedAt.add(const Duration(days: 30));
  }

  static bool _requiresGoogleEventId(String operation) {
    return operation == 'create' || operation == 'update';
  }

  static bool _requiresGoogleTaskId(String operation) {
    return operation == 'create' ||
        operation == 'update' ||
        operation == 'complete';
  }

  static bool _hasRemoteIdentity(TimelineCard card) {
    if (card.kind == TimelineCardKind.task) {
      return card.googleTaskId?.trim().isNotEmpty == true;
    }
    return card.googleEventId?.trim().isNotEmpty == true;
  }

  static String _dateOnly(DateTime value) {
    final utc = value.toUtc();
    final month = utc.month.toString().padLeft(2, '0');
    final day = utc.day.toString().padLeft(2, '0');
    return '${utc.year}-$month-$day';
  }

  static DateTime _taskStart(
    Object? dueDate,
    TimelineCard? existingCard,
    DateTime fallback,
  ) {
    final value = _stringOrNull(dueDate);
    if (value == null) {
      return existingCard?.start ??
          DateTime.utc(fallback.year, fallback.month, fallback.day);
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return existingCard?.start ??
          DateTime.utc(fallback.year, fallback.month, fallback.day);
    }
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  static DateTime _taskEnd(DateTime start, TimelineCard? existingCard) {
    final existingDuration = existingCard?.end.difference(existingCard.start);
    final duration =
        existingDuration != null && existingDuration > Duration.zero
        ? existingDuration
        : const Duration(hours: 1);
    return start.add(duration);
  }

  static DateTime? _dateTimeOrNull(Object? value) {
    if (value is! String) {
      return null;
    }
    return DateTime.tryParse(value)?.toUtc();
  }

  static String? _stringOrNull(Object? value) {
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _optionalString(Object? value) {
    return value is String ? value : null;
  }

  static String? _taskImportTitle(Object? value) {
    return value is String ? value : null;
  }

  static GoogleTaskStatus? _googleTaskStatusOrNull(Object? value) {
    if (value is! String) {
      return null;
    }
    try {
      return GoogleTaskStatus.fromName(value);
    } on FormatException {
      return null;
    }
  }

  static String _importFailureMessage(
    Map<dynamic, dynamic> data,
    String fallback,
  ) {
    final message = data['errorMessage'];
    if (message is String && message.trim().isNotEmpty) {
      return message.trim();
    }
    return fallback;
  }

  static String _messageFrom(FunctionException error, String fallback) {
    final details = error.details;
    if (details is Map) {
      final message = details['errorMessage'] ?? details['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    final reasonPhrase = error.reasonPhrase;
    if (reasonPhrase != null && reasonPhrase.trim().isNotEmpty) {
      return reasonPhrase.trim();
    }
    return fallback;
  }
}

abstract interface class SupabaseCalendarGateway {
  String? get currentUserId;

  Future<List<Map<String, dynamic>>> loadThreadRows(
    String ownerId, {
    required bool onlyVisible,
  });

  Future<List<Map<String, dynamic>>> loadCardRows({
    required String ownerId,
    required String startsAt,
    required String endsBefore,
    required bool onlyVisible,
  });

  Future<List<Map<String, dynamic>>> loadArchivedCardRows({
    required String ownerId,
    required String recoverableAfter,
  });

  Future<List<Map<String, dynamic>>> loadArchivedThreadRows({
    required String ownerId,
    required String recoverableAfter,
  });

  Future<List<Map<String, dynamic>>> loadDependencyRows(String ownerId);

  Future<Map<String, dynamic>> loadCard({
    required String cardId,
    required String ownerId,
  });

  Future<Map<String, dynamic>?> loadCardByGoogleEvent({
    required String ownerId,
    required String googleCalendarId,
    required String googleEventId,
  });

  Future<Map<String, dynamic>?> loadCardByGoogleTask({
    required String ownerId,
    required String googleTaskListId,
    required String googleTaskId,
  });

  Future<Map<String, dynamic>> loadThread({
    required String threadId,
    required String ownerId,
  });

  Future<Map<String, dynamic>> upsertImportedGoogleThread({
    required String ownerId,
    required Map<String, dynamic> row,
  });

  Future<Map<String, dynamic>> insertCard(Map<String, dynamic> row);

  Future<Map<String, dynamic>> updateCard({
    required String id,
    required String ownerId,
    required Map<String, dynamic> row,
  });

  Future<void> deleteCard({required String id, required String ownerId});

  Future<Map<String, dynamic>> updateThread({
    required String id,
    required String ownerId,
    required Map<String, dynamic> row,
  });

  Future<void> deleteThread({required String id, required String ownerId});

  Future<Object?> invokeFunction(
    String name, {
    required Map<String, dynamic> body,
  });
}

final class SupabaseCalendarClientGateway implements SupabaseCalendarGateway {
  SupabaseCalendarClientGateway(this._client);

  final SupabaseClient _client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<List<Map<String, dynamic>>> loadThreadRows(
    String ownerId, {
    required bool onlyVisible,
  }) async {
    var query = _client
        .from('calendar_threads')
        .select()
        .eq('owner_id', ownerId);
    if (onlyVisible) {
      query = query.isFilter('archived_at', null);
    }
    final rows = await query.order('created_at', ascending: true);
    return _rows(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> loadCardRows({
    required String ownerId,
    required String startsAt,
    required String endsBefore,
    required bool onlyVisible,
  }) async {
    var query = _client
        .from('timeline_cards')
        .select()
        .eq('owner_id', ownerId)
        .gte('starts_at', startsAt)
        .lt('starts_at', endsBefore);
    if (onlyVisible) {
      query = query.isFilter('archived_at', null);
    }
    final rows = await query.order('starts_at', ascending: true);
    return _rows(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> loadArchivedCardRows({
    required String ownerId,
    required String recoverableAfter,
  }) async {
    final rows = await _client
        .from('timeline_cards')
        .select()
        .eq('owner_id', ownerId)
        .not('archived_at', 'is', null)
        .gt('archive_expires_at', recoverableAfter)
        .order('archived_at', ascending: false);
    return _rows(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> loadArchivedThreadRows({
    required String ownerId,
    required String recoverableAfter,
  }) async {
    final rows = await _client
        .from('calendar_threads')
        .select()
        .eq('owner_id', ownerId)
        .not('archived_at', 'is', null)
        .gt('archive_expires_at', recoverableAfter)
        .order('archived_at', ascending: false);
    return _rows(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> loadDependencyRows(String ownerId) async {
    final rows = await _client
        .from('dependency_links')
        .select()
        .eq('owner_id', ownerId)
        .order('created_at', ascending: true);
    return _rows(rows);
  }

  @override
  Future<Map<String, dynamic>> loadCard({
    required String cardId,
    required String ownerId,
  }) async {
    final row = await _client
        .from('timeline_cards')
        .select()
        .eq('id', cardId)
        .eq('owner_id', ownerId)
        .single();
    return _row(row);
  }

  @override
  Future<Map<String, dynamic>?> loadCardByGoogleEvent({
    required String ownerId,
    required String googleCalendarId,
    required String googleEventId,
  }) async {
    final row = await _client
        .from('timeline_cards')
        .select()
        .eq('owner_id', ownerId)
        .eq('google_calendar_id', googleCalendarId)
        .eq('google_event_id', googleEventId)
        .maybeSingle();
    return row == null ? null : _row(row);
  }

  @override
  Future<Map<String, dynamic>?> loadCardByGoogleTask({
    required String ownerId,
    required String googleTaskListId,
    required String googleTaskId,
  }) async {
    final row = await _client
        .from('timeline_cards')
        .select()
        .eq('owner_id', ownerId)
        .eq('google_task_list_id', googleTaskListId)
        .eq('google_task_id', googleTaskId)
        .maybeSingle();
    return row == null ? null : _row(row);
  }

  @override
  Future<Map<String, dynamic>> loadThread({
    required String threadId,
    required String ownerId,
  }) async {
    final row = await _client
        .from('calendar_threads')
        .select()
        .eq('id', threadId)
        .eq('owner_id', ownerId)
        .single();
    return _row(row);
  }

  @override
  Future<Map<String, dynamic>> upsertImportedGoogleThread({
    required String ownerId,
    required Map<String, dynamic> row,
  }) async {
    final existing = await _client
        .from('calendar_threads')
        .select()
        .eq('owner_id', ownerId)
        .eq('name', row['name'] as String)
        .eq('thread_group', row['thread_group'] as String)
        .maybeSingle();
    if (existing != null) {
      return _row(existing);
    }
    final inserted = await _client
        .from('calendar_threads')
        .insert(row)
        .select()
        .single();
    return _row(inserted);
  }

  @override
  Future<Map<String, dynamic>> insertCard(Map<String, dynamic> row) async {
    final inserted = await _client
        .from('timeline_cards')
        .insert(row)
        .select()
        .single();
    return _row(inserted);
  }

  @override
  Future<Map<String, dynamic>> updateCard({
    required String id,
    required String ownerId,
    required Map<String, dynamic> row,
  }) async {
    final updated = await _client
        .from('timeline_cards')
        .update(row)
        .eq('id', id)
        .eq('owner_id', ownerId)
        .select()
        .single();
    return _row(updated);
  }

  @override
  Future<void> deleteCard({required String id, required String ownerId}) async {
    await _client
        .from('timeline_cards')
        .delete()
        .eq('id', id)
        .eq('owner_id', ownerId);
  }

  @override
  Future<Map<String, dynamic>> updateThread({
    required String id,
    required String ownerId,
    required Map<String, dynamic> row,
  }) async {
    final updated = await _client
        .from('calendar_threads')
        .update(row)
        .eq('id', id)
        .eq('owner_id', ownerId)
        .select()
        .single();
    return _row(updated);
  }

  @override
  Future<void> deleteThread({
    required String id,
    required String ownerId,
  }) async {
    await _client
        .from('calendar_threads')
        .delete()
        .eq('id', id)
        .eq('owner_id', ownerId);
  }

  @override
  Future<Object?> invokeFunction(
    String name, {
    required Map<String, dynamic> body,
  }) async {
    final response = await _client.functions.invoke(name, body: body);
    return response.data;
  }

  static List<Map<String, dynamic>> _rows(Object? rows) {
    return [
      for (final row in rows as List<Object?>)
        Map<String, dynamic>.from(row as Map),
    ];
  }

  static Map<String, dynamic> _row(Object? row) {
    return Map<String, dynamic>.from(row as Map);
  }
}
