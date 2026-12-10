import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/models/category.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/repositories/category_repository.dart';
import 'package:taskara/screens/task/new_category_sheet.dart';
import 'package:taskara/screens/task/task_form_pickers.dart'
    show CategoryTileFace;
import 'package:taskara/theme/app_theme.dart';
import 'package:taskara/widgets/taskara/calendar/category_art.dart';
import 'package:taskara/widgets/taskara/sheet/sheet_pieces.dart';

/// A repository that keeps what it is asked to write.
class FakeCategoryRepository extends Fake implements CategoryRepository {
  final List<Category> updated = [];
  final List<String> deleted = [];

  @override
  Future<Category> updateCategory(Category category) async {
    updated.add(category);
    return category;
  }

  @override
  Future<void> deleteCategory(String id) async {
    deleted.add(id);
  }
}

Category category(
  String id,
  String name, {
  String colour = '#4F52E8',
  String? icon,
}) {
  final at = DateTime(2030);
  return Category(
    id: id,
    userId: 'guest',
    name: name,
    colour: colour,
    icon: icon,
    createdAt: at,
    updatedAt: at,
  );
}

/// Work has no saved icon, so its art comes from its name.
final Category work = category('work', 'Work');
final Category health = category(
  'health',
  'Health',
  colour: '#34C27A',
  icon: 'ring',
);
final Category home = category('home', 'Home', colour: '#A855F7');

/// Opens the sheet [open] makes, over a bare app that has [categories], in a
/// phone-sized window. Returns the repository that takes its writes.
Future<FakeCategoryRepository> pumpSheet(
  WidgetTester tester, {
  required Future<void> Function(BuildContext context) open,
  List<Category>? categories,
}) async {
  tester.view
    ..physicalSize = const Size(390 * 3, 844 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final repository = FakeCategoryRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        categoryRepositoryProvider.overrideWithValue(repository),
        categoriesProvider.overrideWith(
          (ref) => Stream.value(categories ?? [work, health, home]),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        // Watches the categories, as the screen a sheet opens from does.
        home: Consumer(
          builder: (context, ref, _) {
            ref.watch(categoriesProvider);
            return Scaffold(
              body: TextButton(
                onPressed: () => open(context),
                child: const Text('open'),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await settle(tester);
  return repository;
}

/// Lets a sheet slide in or out. The name field's caret never lets it settle.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// The sheet that edits [category].
Future<FakeCategoryRepository> openEdit(
  WidgetTester tester,
  Category category,
) {
  return pumpSheet(
    tester,
    open: (context) => showEditCategorySheet(context, category),
  );
}

/// The arts the icon grid shows as chosen.
List<CategoryArtKind> chosen(WidgetTester tester) => [
      for (final tile in tester.widgetList<CategoryTileFace>(
        find.byType(CategoryTileFace),
      ))
        if (tile.selected) tile.kind,
    ];

Finder tile(CategoryArtKind kind) => find.byWidgetPredicate(
      (widget) => widget is CategoryTileFace && widget.kind == kind,
    );

/// Whether the button called [label] can be pressed.
bool canPress(WidgetTester tester, String label) {
  final button = tester.widget<SheetActionButton>(
    find.widgetWithText(SheetActionButton, label),
  );
  return button.onTap != null;
}

Future<void> typeName(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settle(tester);
}

const String _taken = 'You already have a category with this name.';

void main() {
  group('the edit sheet', () {
    testWidgets('opens filled in', (tester) async {
      await openEdit(tester, health);

      expect(find.text('Edit category'), findsOneWidget);
      expect(find.text('New category'), findsNothing);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Health');
      expect(chosen(tester), [CategoryArtKind.ring]);
      expect(find.text('Save changes'), findsOneWidget);
      expect(find.text('Delete category'), findsOneWidget);
      expect(find.text(_taken), findsNothing);
    });

    testWidgets('selects what the name gives a category with no icon', (
      tester,
    ) async {
      await openEdit(tester, work);
      expect(chosen(tester), [CategoryArtKind.checklist]);
    });

    testWidgets('selects the art the name gives Home', (tester) async {
      await openEdit(tester, home);
      expect(chosen(tester), [CategoryArtKind.grid]);
    });

    testWidgets('Save changes is off until the name or the icon differs', (
      tester,
    ) async {
      await openEdit(tester, health);
      expect(canPress(tester, 'Save changes'), isFalse);

      // Spaces round the same name are not a change.
      await typeName(tester, ' Health ');
      expect(canPress(tester, 'Save changes'), isFalse);

      await typeName(tester, 'Errands');
      expect(canPress(tester, 'Save changes'), isTrue);

      await typeName(tester, 'Health');
      expect(canPress(tester, 'Save changes'), isFalse);

      // An empty name never saves, even though it differs.
      await typeName(tester, '   ');
      expect(canPress(tester, 'Save changes'), isFalse);

      await typeName(tester, 'Health');
      await tester.tap(tile(CategoryArtKind.book));
      await tester.pump();
      expect(chosen(tester), [CategoryArtKind.book]);
      expect(canPress(tester, 'Save changes'), isTrue);

      // Back on the art it opened with, there is nothing to save again.
      await tester.tap(tile(CategoryArtKind.ring));
      await tester.pump();
      expect(canPress(tester, 'Save changes'), isFalse);
    });

    testWidgets('a name another category has is not saved', (tester) async {
      final repository = await openEdit(tester, health);

      // Case and spaces do not matter.
      await typeName(tester, '  WORK ');
      await press(tester, find.text('Save changes'));

      expect(find.text(_taken), findsOneWidget);
      expect(repository.updated, isEmpty);
      expect(find.text('Edit category'), findsOneWidget);

      // The line goes as soon as the name changes.
      await typeName(tester, '  WORK s');
      expect(find.text(_taken), findsNothing);
      expect(canPress(tester, 'Save changes'), isTrue);
    });

    testWidgets('its own name in other letters is not a duplicate', (
      tester,
    ) async {
      final repository = await openEdit(tester, health);

      await typeName(tester, 'HEALTH');
      await press(tester, find.text('Save changes'));

      expect(find.text(_taken), findsNothing);
      expect(repository.updated.single.name, 'HEALTH');
      expect(find.text('Edit category'), findsNothing);
    });

    testWidgets('saving a new icon also saves its colour', (tester) async {
      final repository = await openEdit(tester, health);

      await tester.tap(tile(CategoryArtKind.book));
      await tester.pump();
      await press(tester, find.text('Save changes'));

      final saved = repository.updated.single;
      expect(saved.id, 'health');
      expect(saved.name, 'Health');
      expect(saved.icon, 'book');
      // The book's colour, not the ring's #34C27A that the category had.
      expect(saved.colour, '#42A5F5');
      expect(find.text('Edit category'), findsNothing);
    });

    testWidgets('saves a trimmed name with the art it opened on', (
      tester,
    ) async {
      final repository = await openEdit(tester, work);

      await typeName(tester, '  Office ');
      await press(tester, find.text('Save changes'));

      final saved = repository.updated.single;
      expect(saved.name, 'Office');
      // A category with no icon keeps the art it showed, now saved.
      expect(saved.icon, 'checklist');
      expect(saved.colour, '#4F52E8');
    });
  });

  group('deleting from the edit sheet', () {
    testWidgets('asks first, in a sheet of its own', (tester) async {
      final repository = await openEdit(tester, health);

      await press(tester, find.text('Delete category'));

      expect(find.text('Edit category'), findsNothing);
      expect(find.text('Delete this category?'), findsOneWidget);
      expect(
        find.text('Tasks in it are kept, without a category.'),
        findsOneWidget,
      );
      expect(find.text('Keep category'), findsOneWidget);
      expect(find.text('Delete category'), findsOneWidget);
      expect(repository.deleted, isEmpty);
    });

    testWidgets('Keep category closes it and deletes nothing', (tester) async {
      final repository = await openEdit(tester, health);
      await press(tester, find.text('Delete category'));

      await press(tester, find.text('Keep category'));

      expect(find.text('Delete this category?'), findsNothing);
      expect(find.text('Edit category'), findsNothing);
      expect(repository.deleted, isEmpty);
      expect(repository.updated, isEmpty);
      // What was under the sheets is still there.
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('Delete category deletes it and closes the sheet', (
      tester,
    ) async {
      final repository = await openEdit(tester, health);
      await press(tester, find.text('Delete category'));

      await press(tester, find.text('Delete category'));

      expect(repository.deleted, ['health']);
      expect(find.text('Delete this category?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a second press deletes once and closes nothing else', (
      tester,
    ) async {
      final repository = await openEdit(tester, health);
      await press(tester, find.text('Delete category'));

      final button = find.text('Delete category');
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(button, warnIfMissed: false);
      await settle(tester);

      expect(repository.deleted, ['health']);
      expect(find.text('open'), findsOneWidget);
    });
  });

  group('the new category sheet', () {
    testWidgets('is as it was: no delete, "Add category" waits for a name', (
      tester,
    ) async {
      await pumpSheet(tester, open: (context) => showNewCategorySheet(context));

      expect(find.text('New category'), findsOneWidget);
      expect(find.text('Edit category'), findsNothing);
      expect(find.text('Delete category'), findsNothing);
      expect(find.text('Save changes'), findsNothing);
      expect(canPress(tester, 'Add category'), isFalse);

      await typeName(tester, 'Errands');
      expect(canPress(tester, 'Add category'), isTrue);
      // It opens on the first art that no category shows.
      expect(chosen(tester), [CategoryArtKind.cards]);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.autofocus, isTrue);
    });
  });
}
