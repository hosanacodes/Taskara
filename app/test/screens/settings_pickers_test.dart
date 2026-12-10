import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/screens/settings/settings_pickers.dart';
import 'package:taskara/theme/app_theme.dart';

/// The app's theme follows [themeModeProvider], as the real app's does.
class _Host extends ConsumerWidget {
  const _Host({required this.onOpen});

  final void Function(BuildContext context) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => onOpen(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
  }
}

/// Lets a sheet slide in or out, and a wheel come to rest.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// Turns the wheel two rows on, half an hour. A drag loses the slop it needs
/// to start, so it goes a little further than two rows.
Future<void> turnTwoRows(WidgetTester tester) async {
  const row = 38.0; // the wheel's row height
  await tester.drag(
    find.byType(ListWheelScrollView),
    const Offset(0, -(2 * row + kTouchSlop)),
  );
  await settle(tester);
}

late SharedPreferences prefs;

/// Opens the app with [stored] in the preferences and presses "open", which
/// runs [onOpen]. Returns the container, to read what was saved.
Future<ProviderContainer> openSheet(
  WidgetTester tester, {
  Map<String, Object> stored = const {},
  required void Function(BuildContext context) onOpen,
}) async {
  SharedPreferences.setMockInitialValues(stored);
  prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: _Host(onOpen: onOpen),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.text('open')),
  );
  await tester.tap(find.text('open'));
  await settle(tester);
  return container;
}

void main() {
  group('the Theme sheet', () {
    testWidgets('applies a choice at once and closes', (tester) async {
      final container = await openSheet(
        tester,
        onOpen: (context) => showThemeSheet(context),
      );
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('Same as phone'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(container.read(themeModeProvider), ThemeMode.system);

      await tester.tap(find.text('Dark'));
      await settle(tester);

      expect(container.read(themeModeProvider), ThemeMode.dark);
      expect(prefs.getString('theme_mode'), 'dark');
      expect(find.text('Theme'), findsNothing);
      // The app itself is dark now.
      final context = tester.element(find.text('open'));
      expect(Theme.of(context).brightness, Brightness.dark);
    });

    testWidgets('has no button, and closing it changes nothing', (tester) async {
      final container = await openSheet(
        tester,
        stored: {'theme_mode': 'light'},
        onOpen: (context) => showThemeSheet(context),
      );
      expect(find.text('Done'), findsNothing);

      await tester.tapAt(const Offset(10, 10));
      await settle(tester);

      expect(find.text('Theme'), findsNothing);
      expect(container.read(themeModeProvider), ThemeMode.light);
      expect(prefs.getString('theme_mode'), 'light');
    });
  });

  group('the Reminder for new tasks sheet', () {
    testWidgets('lists the six choices under its line', (tester) async {
      await openSheet(
        tester,
        onOpen: (context) => showReminderDefaultSheet(context),
      );

      expect(find.text('Reminder for new tasks'), findsOneWidget);
      expect(find.text('Used when you add a task with a date.'), findsOneWidget);
      for (final label in const [
        'None',
        '15 min before',
        '30 min before',
        '1 hour before',
        '2 hours before',
        '1 day before',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Done'), findsNothing);
    });

    testWidgets('saves a choice and closes', (tester) async {
      final container = await openSheet(
        tester,
        onOpen: (context) => showReminderDefaultSheet(context),
      );
      expect(
        container.read(notificationPreferencesProvider).defaultReminderMins,
        60,
      );

      await tester.tap(find.text('2 hours before'));
      await settle(tester);

      expect(find.text('Reminder for new tasks'), findsNothing);
      expect(
        container.read(notificationPreferencesProvider).defaultReminderMins,
        120,
      );
      expect(prefs.getInt('default_reminder_mins'), 120);
    });

    testWidgets('saves None as 0', (tester) async {
      final container = await openSheet(
        tester,
        onOpen: (context) => showReminderDefaultSheet(context),
      );

      await tester.tap(find.text('None'));
      await settle(tester);

      expect(find.text('Reminder for new tasks'), findsNothing);
      expect(
        container.read(notificationPreferencesProvider).defaultReminderMins,
        0,
      );
      expect(prefs.getInt('default_reminder_mins'), 0);
    });
  });

  group('the time sheet', () {
    TimeOfDay? chosen;
    var closed = false;

    void open(BuildContext context, TimeOfDay initial) {
      chosen = null;
      closed = false;
      showTimeSheet(
        context,
        title: 'Start of my day',
        explanation: 'Unfinished tasks move to today at this time.',
        initial: initial,
      ).then((time) {
        chosen = time;
        closed = true;
      });
    }

    testWidgets('shows its title, line, wheel and Done', (tester) async {
      await openSheet(
        tester,
        onOpen: (context) => open(context, const TimeOfDay(hour: 7, minute: 0)),
      );

      expect(find.text('Start of my day'), findsOneWidget);
      expect(
        find.text('Unfinished tasks move to today at this time.'),
        findsOneWidget,
      );
      expect(find.byType(ListWheelScrollView), findsOneWidget);
      expect(find.text('07:00'), findsOneWidget);
      expect(find.text('07:15'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('Done returns the time on the wheel', (tester) async {
      await openSheet(
        tester,
        onOpen: (context) => open(context, const TimeOfDay(hour: 7, minute: 0)),
      );

      await turnTwoRows(tester);
      await settle(tester);
      await tester.tap(find.text('Done'));
      await settle(tester);

      expect(closed, isTrue);
      expect(chosen, const TimeOfDay(hour: 7, minute: 30));
    });

    testWidgets('Done with the wheel untouched returns the time it opened on',
        (tester) async {
      await openSheet(
        tester,
        onOpen: (context) => open(context, const TimeOfDay(hour: 6, minute: 45)),
      );

      await tester.tap(find.text('Done'));
      await settle(tester);

      expect(closed, isTrue);
      expect(chosen, const TimeOfDay(hour: 6, minute: 45));
    });

    testWidgets('closing any other way returns nothing', (tester) async {
      await openSheet(
        tester,
        onOpen: (context) => open(context, const TimeOfDay(hour: 7, minute: 0)),
      );
      await turnTwoRows(tester);

      // A tap on the scrim.
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);

      expect(closed, isTrue);
      expect(chosen, isNull);
    });

    testWidgets('a stored time off the quarter hours is on the wheel',
        (tester) async {
      await openSheet(
        tester,
        onOpen: (context) => open(context, const TimeOfDay(hour: 7, minute: 10)),
      );

      // It sits between 07:00 and 07:15, as the task form's wheel shows one.
      expect(find.text('07:10'), findsOneWidget);
      expect(find.text('07:00'), findsOneWidget);
      expect(find.text('07:15'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await settle(tester);
      expect(chosen, const TimeOfDay(hour: 7, minute: 10));
    });
  });
}
