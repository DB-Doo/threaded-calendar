import 'sync_status.dart';

const _unset = Object();

enum TimelineCardKind { event, task, reminder }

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
  final DateTime? archivedAt;
  final DateTime? archiveExpiresAt;

  bool get isGoogleBacked => googleEventId != null;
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
}
