sealed class SyncStatus {
  const SyncStatus();

  const factory SyncStatus.synced() = SyncedStatus;
  const factory SyncStatus.pending(String operation) = PendingSyncStatus;
  const factory SyncStatus.failed(String message) = FailedSyncStatus;
  const factory SyncStatus.conflict(String message) = ConflictSyncStatus;

  bool get isPending => this is PendingSyncStatus;
  bool get isFailed => this is FailedSyncStatus;
  bool get isConflict => this is ConflictSyncStatus;
}

final class SyncedStatus extends SyncStatus {
  const SyncedStatus();
}

final class PendingSyncStatus extends SyncStatus {
  const PendingSyncStatus(this.operation);
  final String operation;
}

final class FailedSyncStatus extends SyncStatus {
  const FailedSyncStatus(this.message);
  final String message;
}

final class ConflictSyncStatus extends SyncStatus {
  const ConflictSyncStatus(this.message);
  final String message;
}
