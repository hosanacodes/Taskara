import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:taskara/models/category.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/screens/settings/settings_categories_screen.dart';
import 'package:taskara/theme/app_theme.dart';
import 'package:taskara/widgets/taskara/calendar/category_art.dart';
import 'package:taskara/widgets/taskara/frosted_card.dart';

Category category(String id, String name, {String? icon}) {
  final at = DateTime(2030);
  return Category(
    id: id,
    userId: 'guest',
    name: name,
    colour: '#4F52E8',
    icon: icon,
    createdAt: at,
    updatedAt: at,
  );
}

/// Opens the Categories screen on a phone-sized window at [start], with
/// "Settings" under it as a stand-in for the Settings tab.
Future<GoRouter> pumpScreen(
  WidgetTester tester, {
  required List<Category> categories,
  String start = '/settings/categories',
}) async {
  tester.view
    ..physicalSize = const Size(390 * 3, 844 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: start,
    routes: [
      GoRoute(
        path: '/settings',
        builder: (context, state) => const Scaffold(body: Text('the tab')),
        routes: [
          GoRoute(
            path: 'categories',
            builder: (context, state) => const SettingsCategoriesScreen(),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        categoriesProvider.overrideWith((ref) => Stream.value(categories)),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return router;
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  final categories = [
    category('work', 'Work'),
    category('health', 'Health', icon: 'ring'),
    category('home', 'Home'),
  ];

  group('the Categories screen', () {
    testWidgets('lists the categories in the provider\'s order, then adds', (
      tester,
    ) async {
      await pumpScreen(tester, categories: categories);

      expect(find.text('Categories'), findsOneWidget);
      final tops = [
        for (final text in ['Work', 'Health', 'Home', 'Add a category'])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()));
      expect(tops.toSet(), hasLength(4));
      expect(find.byType(CategoryArt), findsNWidgets(3));
    });

    testWidgets('shows only "Add a category" with no categories', (
      tester,
    ) async {
      await pumpScreen(tester, categories: const []);

      expect(find.text('Add a category'), findsOneWidget);
      expect(find.byType(CategoryArt), findsNothing);
    });

    testWidgets('puts the header and the card where the mockup does', (
      tester,
    ) async {
      await pumpScreen(tester, categories: categories);

      // The mockup's back square is 44 (42 and a 1 px border each side) at
      // (16, 42); the title is 12 after it and the card 18 under it.
      expect(tester.getTopLeft(find.text('Categories')).dx, 16 + 44 + 12);
      final back = tester.getRect(find.byType(InkWell).first);
      expect(back, const Rect.fromLTWH(16, 42, 44, 44));
      final card = tester.getRect(find.byType(FrostedCard));
      expect(card.left, 16);
      expect(card.right, 390 - 16);
      expect(card.top, 42 + 44 + 18);

      // Each row is 52 high. The mockup draws a row's hairline as the border of
      // its text part, so from the second row on the text sits half a pixel
      // lower: 52.5 between two names.
      final work = tester.getCenter(find.text('Work')).dy;
      final health = tester.getCenter(find.text('Health')).dy;
      expect(health - work, closeTo(52.5, 0.01));
    });

    testWidgets('a category\'s row opens its edit sheet, filled in', (
      tester,
    ) async {
      await pumpScreen(tester, categories: categories);

      await tester.tap(find.text('Health'));
      await settle(tester);

      expect(find.text('Edit category'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Health');
    });

    testWidgets('"Add a category" opens the new category sheet', (tester) async {
      await pumpScreen(tester, categories: categories);

      await tester.tap(find.text('Add a category'));
      await settle(tester);

      expect(find.text('New category'), findsOneWidget);
    });

    testWidgets('the chevron goes back to what it was opened from', (
      tester,
    ) async {
      final router = await pumpScreen(tester, categories: categories);

      // Opened over the tab, as the Settings row does.
      router.go('/settings');
      await settle(tester);
      expect(find.text('the tab'), findsOneWidget);
      unawaited(router.push('/settings/categories'));
      await settle(tester);
      expect(find.text('Categories'), findsOneWidget);

      await tester.tapAt(const Offset(16 + 22, 42 + 22));
      await settle(tester);

      expect(find.text('Categories'), findsNothing);
      expect(find.text('the tab'), findsOneWidget);
    });

    testWidgets('with nothing to go back to, the chevron goes to Settings', (
      tester,
    ) async {
      // A child route always has its parent under it, so the way here is a
      // bare location that has none.
      tester.view
        ..physicalSize = const Size(390 * 3, 844 * 3)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/categories',
        routes: [
          GoRoute(
            path: '/categories',
            builder: (context, state) => const SettingsCategoriesScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const Scaffold(body: Text('the tab')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            categoriesProvider.overrideWith(
              (ref) => Stream.value(categories),
            ),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await settle(tester);

      await tester.tapAt(const Offset(16 + 22, 42 + 22));
      await settle(tester);

      expect(find.text('the tab'), findsOneWidget);
    });
  });
}
