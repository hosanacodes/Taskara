import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/database/app_database.dart';
import 'package:taskara/repositories/category_repository.dart';

void main() {
  late AppDatabase db;
  late CategoryRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = CategoryRepository(db);
  });

  tearDown(() => db.close());

  final defaultNames = [for (final c in defaultCategories) c.name];

  /// Every category row of [userId], deleted ones included.
  Future<List<CategoryRow>> rowsOf(String userId) =>
      db.categoriesDao.getCategoriesOwnedBy(userId);

  /// The sync queue's category items.
  Future<List<SyncQueueRow>> queued() async {
    final items = await db.select(db.syncQueueTable).get();
    return items.where((i) => i.entityType == 'category').toList();
  }

  group('createDefaultCategories', () {
    test('the first call creates the five and queues each', () async {
      await repo.createDefaultCategories('u');

      final rows = await rowsOf('u');
      expect(rows.map((r) => r.name), unorderedEquals(defaultNames));
      for (final c in defaultCategories) {
        final row = rows.singleWhere((r) => r.name == c.name);
        expect(row.colour, c.colour);
        expect(row.icon, c.icon);
        expect(row.deletedAt, isNull);
      }

      final items = await queued();
      expect(
        items.map((i) => i.entityId),
        unorderedEquals(rows.map((r) => r.id)),
      );
      expect(items.every((i) => i.operation == 'create'), isTrue);
    });

    test('a second call creates none', () async {
      await repo.createDefaultCategories('u');
      final before = await rowsOf('u');

      await repo.createDefaultCategories('u');

      expect(await rowsOf('u'), unorderedEquals(before));
      expect(await queued(), hasLength(5));
    });

    test('two calls started together leave five', () async {
      final first = repo.createDefaultCategories('u');
      final second = repo.createDefaultCategories('u');
      await Future.wait([first, second]);

      final rows = await rowsOf('u');
      expect(rows.map((r) => r.name), unorderedEquals(defaultNames));
      expect(await queued(), hasLength(5));
    });

    test('a user who already has "work" gets the other four', () async {
      // Neither the case nor the spaces make it a different name.
      final own = await repo.createCategory(
        userId: 'u',
        name: ' work ',
        colour: '#000000',
      );

      await repo.createDefaultCategories('u');

      final rows = await rowsOf('u');
      expect(
        rows.map((r) => r.name),
        unorderedEquals([' work ', 'Health', 'Personal', 'Finance', 'Home']),
      );
      // The user's own category is left as it was.
      final kept = rows.singleWhere((r) => r.id == own.id);
      expect(kept.colour, '#000000');
      expect(kept.icon, isNull);
      // One item for the user's own, four for the ones created now.
      expect(await queued(), hasLength(5));
    });

    test('a deleted default does not come back', () async {
      await repo.createDefaultCategories('u');
      final home = (await rowsOf('u')).singleWhere((r) => r.name == 'Home');
      await repo.deleteCategory(home.id);

      await repo.createDefaultCategories('u');

      expect(await rowsOf('u'), hasLength(5));
      final live = await db.categoriesDao.getAllCategories('u');
      expect(live.map((r) => r.name), isNot(contains('Home')));
      expect(live, hasLength(4));
      // Five creates and the delete, nothing new.
      expect(await queued(), hasLength(6));
    });

    test("another user's categories do not count", () async {
      await repo.createDefaultCategories('v');
      final others = await rowsOf('v');

      await repo.createDefaultCategories('u');

      final rows = await rowsOf('u');
      expect(rows.map((r) => r.name), unorderedEquals(defaultNames));
      expect(await rowsOf('v'), unorderedEquals(others));
      expect(await queued(), hasLength(10));
    });
  });
}
