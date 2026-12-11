import 'package:taskara/database/app_database.dart';

/// App-level model for a single item in the local sync queue.
///
/// A create, update or delete made on the device is queued whether or not the
/// device is online. SyncService reads the signed-in user's items and sends
/// them to POST /sync on the backend in batches.
///
/// Mirrors a row of the sync_queue table. SyncService builds each change of the
/// request from these fields, sending [payload] decoded from its JSON string.
class SyncQueueItem {
  final String id;

  /// 'task' | 'category' | 'tag' — matches backend entity_type field
  final String entityType;

  /// UUID of the entity being synced
  final String entityId;

  /// 'create' | 'update' | 'delete' — matches backend operation field
  final String operation;

  /// JSON string of the full entity at time of change —
  /// sent as-is in the POST /sync payload field
  final String payload;

  final DateTime createdAt;

  /// How many times this item has been attempted and failed
  final int attempts;

  /// Last error message from the server or network — null if no error yet
  final String? lastError;

  const SyncQueueItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payload,
    required this.createdAt,
    required this.attempts,
    this.lastError,
  });

  // ── Convenience getters ───────────────────────────────────────────────────

  /// Whether this item has failed enough times to be considered stuck.
  /// Items with 3+ failed attempts are flagged for review.
  bool get isStuck => attempts >= 3;

  // ── fromRow ───────────────────────────────────────────────────────────────

  factory SyncQueueItem.fromRow(SyncQueueRow row) {
    return SyncQueueItem(
      id: row.id,
      entityType: row.entityType,
      entityId: row.entityId,
      operation: row.operation,
      payload: row.payload,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      attempts: row.attempts,
      lastError: row.lastError,
    );
  }

  // ── toSyncPayload — builds the exact JSON the backend POST /sync expects ──

  /// Converts this item into the change object format expected by
  /// the batch sync endpoint in sync.py:
  /// { entity_type, entity_id, operation, payload }
  Map<String, dynamic> toSyncPayload() {
    return {
      'entity_type': entityType,
      'entity_id': entityId,
      'operation': operation,
      'payload': payload,
    };
  }

  // ── copyWith ──────────────────────────────────────────────────────────────

  SyncQueueItem copyWith({
    String? id,
    String? entityType,
    String? entityId,
    String? operation,
    String? payload,
    DateTime? createdAt,
    int? attempts,
    String? lastError,
  }) {
    return SyncQueueItem(
      id: id ?? this.id,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      operation: operation ?? this.operation,
      payload: payload ?? this.payload,
      createdAt: createdAt ?? this.createdAt,
      attempts: attempts ?? this.attempts,
      lastError: lastError ?? this.lastError,
    );
  }

  @override
  String toString() =>
      'SyncQueueItem(id: $id, entityType: $entityType, operation: $operation, attempts: $attempts)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SyncQueueItem && other.id == id;

  @override
  int get hashCode => id.hashCode;
}