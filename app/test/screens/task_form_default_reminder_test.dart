import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/models/category.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/screens/task/task_form_sheet.dart';
import 'package:taskara/theme/app_theme.dart';

/// Opens the add-task sheet over a bare app, with [defaultMins] stored as the
/// Settings default reminder (none stored when it is null). [onDay] is the day
/// the sheet opens on, as from the Calendar.
Future<void> openForm(
  WidgetTester tester, {
  int? defaultMins,
  DateTime? onDay,
}) async {
  SharedPreferences.setMockInitialValues({
    if (defaultMins != null) 'default_reminder_mins': defaultMins,
  });
  final prefs = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        categoriesProvider.overrideWith(
          (ref) => Stream.value(const <Category>[]),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showTaskFormSheet(context, initialDueDate: onDay),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // The sheet slides in; its text field's caret never lets it settle.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// What the Reminder cell of the form says.
String reminderCell(WidgetTester tester) {
  final cell = find
      .ancestor(of: find.text('Reminder'), matching: find.byType(InkWell))
      .first;
  final texts = tester
      .widgetList<Text>(find.descendant(of: cell, matching: find.byType(Text)))
      .map((text) => text.data)
      .whereType<String>()
      .where((text) => text != 'Reminder')
      .toList();
  expect(texts, hasLength(1), reason: 'the cell has a label and one value');
  return texts.single;
}

/// Gives the open form its first day by choosing Today.
Future<void> pickToday(WidgetTester tester) async {
  await tester.tap(find.text('Add date'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.text('Today'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  final day = DateTime(2030, 1, 15);

  group('a new dated task and the default reminder from Settings', () {
    testWidgets('takes the 1 hour of a fresh install', (tester) async {
      await openForm(tester, onDay: day);
      expect(reminderCell(tester), '1 hour before');
    });

    testWidgets('takes the one that is set', (tester) async {
      await openForm(tester, defaultMins: 120, onDay: day);
      expect(reminderCell(tester), '2 hours before');
    });

    testWidgets('gets no reminder when the default is 0', (tester) async {
      await openForm(tester, defaultMins: 0, onDay: day);
      expect(reminderCell(tester), 'None');
    });

    testWidgets('gets no reminder from a day chosen in the form with 0',
        (tester) async {
      await openForm(tester, defaultMins: 0);
      // No day yet, so no reminder either way.
      expect(reminderCell(tester), 'None');

      await pickToday(tester);
      expect(find.text('Add date'), findsNothing);
      expect(reminderCell(tester), 'None');
    });

    testWidgets('takes the default from a day chosen in the form',
        (tester) async {
      await openForm(tester, defaultMins: 120);
      expect(reminderCell(tester), 'None');

      await pickToday(tester);
      expect(reminderCell(tester), '2 hours before');
    });
  });
}
