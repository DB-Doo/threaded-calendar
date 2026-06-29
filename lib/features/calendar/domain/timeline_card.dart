import 'sync_status.dart';

const _unset = Object();

enum TimelineCardKind { event, task, reminder }

enum GoogleTaskStatus {
  needsAction,
  completed;

  static GoogleTaskStatus? fromName(String? value) {
    return switch (value) {
      'needsAction' => GoogleTaskStatus.needsAction,
      'completed' => GoogleTaskStatus.completed,
      null => null,
      _ => throw FormatException('Unknown google_task_status value: $value'),
    };
  }
}

final class TimelineCard {
  const TimelineCard({
    required this.id,
    required this.threadId,
    required this.title,
    required this.start,
    required this.end,
    required this.kind,
    required this.syncStatus,
    this.notes,
    this.googleCalendarId,
    this.googleEventId,
    this.googleTaskListId,
    this.googleTaskId,
    this.googleTaskStatus,
    this.googleTaskCompletedAt,
    this.archivedAt,
    this.archiveExpiresAt,
  });

  final String id;
  final String threadId;
  final String title;
  final DateTime start;
  final DateTime end;
  final TimelineCardKind kind;
  final SyncStatus syncStatus;
  final String? notes;
  final String? googleCalendarId;
  final String? googleEventId;
  final String? googleTaskListId;
  final String? googleTaskId;
  final GoogleTaskStatus? googleTaskStatus;
  final DateTime? googleTaskCompletedAt;
  final DateTime? archivedAt;
  final DateTime? archiveExpiresAt;

  bool get isGoogleBacked => googleEventId != null || isGoogleTaskBacked;
  bool get isGoogleTaskBacked =>
      _trimmedGoogleTaskIdentityOrNull(googleTaskListId) != null &&
      _trimmedGoogleTaskIdentityOrNull(googleTaskId) != null;
  bool get isCompletedTask => googleTaskStatus == GoogleTaskStatus.completed;
  bool get requiresDeleteConfirmation => isGoogleBacked;
  bool get isArchived => archivedAt != null;

  TimelineCard copyWith({
    String? id,
    String? threadId,
    String? title,
    DateTime? start,
    DateTime? end,
    TimelineCardKind? kind,
    SyncStatus? syncStatus,
    Object? notes = _unset,
    Object? googleCalendarId = _unset,
    Object? googleEventId = _unset,
    Object? googleTaskListId = _unset,
    Object? googleTaskId = _unset,
    Object? googleTaskStatus = _unset,
    Object? googleTaskCompletedAt = _unset,
    Object? archivedAt = _unset,
    Object? archiveExpiresAt = _unset,
  }) {
    return TimelineCard(
      id: id ?? this.id,
      threadId: threadId ?? this.threadId,
      title: title ?? this.title,
      start: start ?? this.start,
      end: end ?? this.end,
      kind: kind ?? this.kind,
      syncStatus: syncStatus ?? this.syncStatus,
      notes: identical(notes, _unset) ? this.notes : notes as String?,
      googleCalendarId: identical(googleCalendarId, _unset)
          ? this.googleCalendarId
          : googleCalendarId as String?,
      googleEventId: identical(googleEventId, _unset)
          ? this.googleEventId
          : googleEventId as String?,
      googleTaskListId: identical(googleTaskListId, _unset)
          ? this.googleTaskListId
          : googleTaskListId as String?,
      googleTaskId: identical(googleTaskId, _unset)
          ? this.googleTaskId
          : googleTaskId as String?,
      googleTaskStatus: identical(googleTaskStatus, _unset)
          ? this.googleTaskStatus
          : googleTaskStatus as GoogleTaskStatus?,
      googleTaskCompletedAt: identical(googleTaskCompletedAt, _unset)
          ? this.googleTaskCompletedAt
          : googleTaskCompletedAt as DateTime?,
      archivedAt: identical(archivedAt, _unset)
          ? this.archivedAt
          : archivedAt as DateTime?,
      archiveExpiresAt: identical(archiveExpiresAt, _unset)
          ? this.archiveExpiresAt
          : archiveExpiresAt as DateTime?,
    );
  }

  TimelineCard rescheduled({required DateTime start, required DateTime end}) {
    return copyWith(start: start, end: end);
  }

  TimelineCard completedTask(DateTime completedAt) {
    return copyWith(
      googleTaskStatus: GoogleTaskStatus.completed,
      googleTaskCompletedAt: completedAt.toUtc(),
    );
  }

  TimelineCard reopenedTask() {
    return copyWith(
      googleTaskStatus: GoogleTaskStatus.needsAction,
      googleTaskCompletedAt: null,
    );
  }
}

String? _trimmedGoogleTaskIdentityOrNull(String? value) {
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

bool _isSqlIdentityWhitespace(int codeUnit) {
  return codeUnit == 0x20 || (codeUnit >= 0x09 && codeUnit <= 0x0d);
}
