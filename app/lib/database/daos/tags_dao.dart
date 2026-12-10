import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../app_database.dart';
import '../tables/tags_table.dart';
import '../tables/tasks_table.dart';

part 'tags_dao.g.dart';

const _uuid = Uuid();

/// Data Access Object for tags.
///
/// Tags are free-form labels attached to tasks via the task_tags
/// junction table. A tag row is shared across all tasks that use it.
@DriftAccessor(tables: [TagsTable, TaskTagsTable])
class TagsDao extends DatabaseAccessor<AppDatabase> with _$TagsDaoMixin {
  TagsDao(super.db);

  // ── Watches ───────────────────────────────────────────────────────────────

  /// Stream of all tags, alphabetically sorted.
  /// Watched by the tag provider — used in task form tag picker.
  Stream<List<TagRow>> watchAllTags() {
    return (select(tagsTable)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  // ── One-shot reads ────────────────────────────────────────────────────────

  /// Get all tags — used when building tag chips on task cards.
  Future<List<TagRow>> getAllTags() {
    return (select(tagsTable)
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Get a single tag by ID.
  Future<TagRow?> getTagById(String id) {
    return (select(tagsTable)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Get a tag by name — used to avoid duplicates before inserting.
  Future<TagRow?> getTagByName(String name) {
    return (select(tagsTable)..where((t) => t.name.equals(name)))
        .getSingleOrNull();
  }

  /// Get all tags for a specific task.
  /// Joins task_tags → tags to return the full TagRow list.
  Future<List<TagRow>> getTagsForTask(String taskId) async {
    final taskTagRows = await (select(taskTagsTable)
          ..where((tt) => tt.taskId.equals(taskId)))
        .get();

    final tagIds = taskTagRows.map((tt) => tt.tagId).toList();
    if (tagIds.isEmpty) return [];

    return (select(tagsTable)..where((t) => t.id.isIn(tagIds))).get();
  }

  // ── Writes ────────────────────────────────────────────────────────────────

  /// Insert a new tag. Returns the inserted row.
  Future<void> insertTag(TagsTableCompanion tag) {
    return into(tagsTable).insert(tag);
  }

  /// Find an existing tag by name or insert it if it doesn't exist.
  /// Mirrors the backend _resolve_tags() helper in tasks.py.
  /// The lookup is within [userId]'s own tags.
  Future<TagRow> findOrCreateTag(String name, String userId) async {
    final existing = await (select(tagsTable)
          ..where((t) => t.name.equals(name) & t.userId.equals(userId))
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) return existing;

    final id = _uuid.v4();
    final companion = TagsTableCompanion(
      id: Value(id),
      userId: Value(userId),
      name: Value(name),
    );
    await into(tagsTable).insert(companion);
    return TagRow(id: id, userId: userId, name: name);
  }

  /// Every tag row owned by [userId].
  Future<List<TagRow>> getTagsOwnedBy(String userId) {
    return (select(tagsTable)..where((t) => t.userId.equals(userId))).get();
  }

  /// Removes every tag row owned by [userId]. The links to them are removed
  /// with the tasks that hold them.
  Future<int> deleteTagsOwnedBy(String userId) {
    return (delete(tagsTable)..where((t) => t.userId.equals(userId))).go();
  }

  /// Moves every tag row owned by [fromUserId] to [toUserId].
  Future<int> transferOwner(String fromUserId, String toUserId) {
    return (update(tagsTable)..where((t) => t.userId.equals(fromUserId)))
        .write(TagsTableCompanion(userId: Value(toUserId)));
  }

  /// Links every task of tag [fromId] to tag [toId] instead, once where it
  /// had both, then removes [fromId].
  Future<void> mergeTag(String fromId, String toId) async {
    final links = await (select(taskTagsTable)
          ..where((tt) => tt.tagId.equals(fromId)))
        .get();
    for (final link in links) {
      await into(taskTagsTable).insert(
        TaskTagsTableCompanion(
          taskId: Value(link.taskId),
          tagId: Value(toId),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
    await deleteTag(fromId);
  }

  /// Hard-delete a tag and its task_tags junction rows.
  /// SQLite foreign key cascade handles task_tags cleanup if enabled,
  /// but we delete explicitly to be safe.
  Future<void> deleteTag(String id) async {
    await (delete(taskTagsTable)..where((tt) => tt.tagId.equals(id))).go();
    await (delete(tagsTable)..where((t) => t.id.equals(id))).go();
  }
}