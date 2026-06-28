import 'dart:ui' show Color;

const _unset = Object();

final class CalendarThread {
  const CalendarThread({
    required this.id,
    required this.name,
    required this.group,
    required this.color,
    this.archivedAt,
    this.archiveExpiresAt,
  });

  final String id;
  final String name;
  final String group;
  final Color color;
  final DateTime? archivedAt;
  final DateTime? archiveExpiresAt;

  bool get isArchived => archivedAt != null;

  CalendarThread copyWith({
    String? id,
    String? name,
    String? group,
    Color? color,
    Object? archivedAt = _unset,
    Object? archiveExpiresAt = _unset,
  }) {
    return CalendarThread(
      id: id ?? this.id,
      name: name ?? this.name,
      group: group ?? this.group,
      color: color ?? this.color,
      archivedAt: identical(archivedAt, _unset)
          ? this.archivedAt
          : archivedAt as DateTime?,
      archiveExpiresAt: identical(archiveExpiresAt, _unset)
          ? this.archiveExpiresAt
          : archiveExpiresAt as DateTime?,
    );
  }
}
