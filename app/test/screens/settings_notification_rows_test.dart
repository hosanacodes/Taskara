import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/notification_permission_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/screens/settings/settings_page.dart';
import 'package:taskara/theme/app_theme.dart';
import 'package:taskara/widgets/taskara/settings/settings_pieces.dart';

class _Auth extends AuthNotifier {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.guest, userId: 'guest');
}

/// Holds the state it is given and records the rows' taps.
class FakePermissions extends NotificationPermissionNotifier {
  FakePermissions(this.initial);

  final NotificationPermissions initial;
  final taps = <String>[];

  @override
  NotificationPermissions build() => initial;

  void become(NotificationPermissions next) => state = next;

  @override
  Future<void> turnOnNotifications() async => taps.add('notifications');

  @override
  Future<void> allowExactAlarms() async => taps.add('exact alarms');
}

const String offLabel = 'Notifications are off';
const String offLine = "Reminders and alerts can't reach you";
const String lateLabel = 'Reminders may arrive late';
const String lateLine = 'Allow alarms so they arrive on time';

Future<FakePermissions> pumpSettings(
  WidgetTester tester,
  NotificationPermissions initial,
) async {
  tester.view
    ..physicalSize = const Size(390, 2600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final permissions = FakePermissions(initial);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authProvider.overrideWith(_Auth.new),
        categoriesProvider.overrideWith((ref) => Stream.value(const [])),
        notificationPermissionProvider.overrideWith(() => permissions),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SettingsPage()),
      ),
    ),
  );
  await tester.pump();
  return permissions;
}

/// The rows of the card that holds Morning summary, from the top.
List<SettingsRow> notificationRows(WidgetTester tester) {
  final card = find.ancestor(
    of: find.text('Morning summary'),
    matching: find.byType(SettingsCard),
  );
  return tester
      .widgetList<SettingsRow>(
        find.descendant(of: card, matching: find.byType(SettingsRow)),
      )
      .toList();
}

void main() {
  const bothOn = NotificationPermissions();
  const exactOff = NotificationPermissions(exactAlarmsOn: false);
  const notificationsOff = NotificationPermissions(notificationsOn: false);
  const bothOff =
      NotificationPermissions(notificationsOn: false, exactAlarmsOn: false);

  testWidgets('no row is added while both are on', (tester) async {
    await pumpSettings(tester, bothOn);

    expect(
      notificationRows(tester).map((row) => row.label),
      ['Morning summary', 'Overdue alerts'],
    );
  });

  for (final (name, state) in [
    ('only notifications are', notificationsOff),
    ('both are', bothOff),
  ]) {
    testWidgets('"$offLabel" comes first, alone, while $name off',
        (tester) async {
      final permissions = await pumpSettings(tester, state);

      final rows = notificationRows(tester);
      expect(
        rows.map((row) => row.label),
        [offLabel, 'Morning summary', 'Overdue alerts'],
      );
      expect(rows.first.explanation, offLine);
      expect(rows.first.icon, SettingsIconKind.overdue);
      expect(rows.first.chevron, isTrue);
      expect(rows.first.destructive, isFalse);

      await tester.tap(find.text(offLabel));
      expect(permissions.taps, ['notifications']);
    });
  }

  testWidgets('"$lateLabel" comes first while only exact alarms are off',
      (tester) async {
    final permissions = await pumpSettings(tester, exactOff);

    final rows = notificationRows(tester);
    expect(
      rows.map((row) => row.label),
      [lateLabel, 'Morning summary', 'Overdue alerts'],
    );
    expect(rows.first.explanation, lateLine);
    expect(rows.first.icon, SettingsIconKind.overdue);
    expect(rows.first.chevron, isTrue);
    expect(rows.first.destructive, isFalse);

    await tester.tap(find.text(lateLabel));
    expect(permissions.taps, ['exact alarms']);
  });

  testWidgets('a row goes once its setting is on', (tester) async {
    final permissions = await pumpSettings(tester, bothOff);

    permissions.become(exactOff);
    await tester.pump();
    expect(find.text(offLabel), findsNothing);
    expect(find.text(lateLabel), findsOneWidget);

    permissions.become(bothOn);
    await tester.pump();
    expect(find.text(lateLabel), findsNothing);
  });
}
