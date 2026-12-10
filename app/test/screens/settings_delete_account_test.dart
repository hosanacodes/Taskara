import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/screens/settings/settings_page.dart';
import 'package:taskara/theme/app_theme.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/sheet/sheet_pieces.dart';
import 'package:taskara/widgets/taskara/sheet/taskara_sheet.dart';

const _failure = 'Could not delete your account. Try again.';
const _deletedMessage =
    'Your account will be removed in 30 days. Sign in before then to keep it.';

/// A signed-in user whose delete is counted. It waits for [gate] when there is
/// one, as a slow connection would, and then fails with [failWith] when that is
/// set, or else signs the user out.
class FakeAuth extends AuthNotifier {
  int deleteCalls = 0;
  Completer<void>? gate;
  Object? failWith;

  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        displayName: 'Test',
        email: 'test@example.com',
      );

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
    await gate?.future;
    final failure = failWith;
    if (failure != null) throw failure;
    state = const AuthState.unauthenticated();
  }
}

/// Lets a sheet slide in or out.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// Opens the Settings page for [auth], on a window tall enough to show every
/// row, in a Scaffold, which a snackbar needs.
Future<void> pumpSettings(WidgetTester tester, FakeAuth auth) async {
  tester.view
    ..physicalSize = const Size(390, 2600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        authProvider.overrideWith(() => auth),
        categoriesProvider.overrideWith((ref) => Stream.value(const [])),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        home: const Scaffold(body: SettingsPage()),
      ),
    ),
  );
  await tester.pump();
}

/// The Delete account row, which shares its words with the sheet's button.
Finder get deleteRow => find.descendant(
      of: find.byType(SettingsPage),
      matching: find.text('Delete account'),
    );

/// The sheet's red button, with whatever it says.
Finder sheetText(String text) => find.descendant(
      of: find.byType(TaskaraSheet),
      matching: find.text(text),
    );

Finder get deleteButton => sheetText('Delete account');
Finder get deletingButton => sheetText('Deleting...');
Finder get keepButton => find.widgetWithText(SheetActionButton, 'Keep my account');

Future<void> openSheet(WidgetTester tester) async {
  await tester.tap(deleteRow);
  await settle(tester);
}

void main() {
  late FakeAuth auth;

  setUp(() => auth = FakeAuth());

  group('the Delete account row', () {
    testWidgets('opens the sheet, as the mockups draw it, and deletes nothing',
        (tester) async {
      await pumpSettings(tester, auth);
      expect(find.text('Delete your account?'), findsNothing);

      await openSheet(tester);

      expect(find.text('Delete your account?'), findsOneWidget);
      expect(
        find.text(
          'Your account and everything synced to it will be permanently '
          'removed after a 30-day grace period. This cannot be undone after '
          'that.',
        ),
        findsOneWidget,
      );
      expect(keepButton, findsOneWidget);
      expect(deleteButton, findsOneWidget);
      expect(auth.deleteCalls, 0);

      // The red text button is red, in the theme's red.
      final tokens = Theme.of(tester.element(find.text('Delete your account?')))
          .extension<TaskaraTokens>()!;
      expect(tester.widget<Text>(deleteButton).style!.color, tokens.red);
    });

    testWidgets('"Keep my account" closes the sheet without deleting',
        (tester) async {
      await pumpSettings(tester, auth);
      await openSheet(tester);

      await tester.tap(keepButton);
      await settle(tester);

      expect(find.text('Delete your account?'), findsNothing);
      expect(auth.deleteCalls, 0);
      // Still signed in: the Account group is still on the page.
      expect(find.text('Account'), findsOneWidget);
      expect(deleteRow, findsOneWidget);
    });

    testWidgets('a tap outside the sheet closes it without deleting',
        (tester) async {
      await pumpSettings(tester, auth);
      await openSheet(tester);

      await tester.tapAt(const Offset(10, 10));
      await settle(tester);

      expect(find.text('Delete your account?'), findsNothing);
      expect(auth.deleteCalls, 0);
    });

    testWidgets('"Delete account" deletes once, even when tapped twice',
        (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await openSheet(tester);

      // Both taps arrive before the sheet has had a frame to change in.
      await tester.tap(deleteButton);
      await tester.tap(deleteButton, warnIfMissed: false);
      await settle(tester);

      expect(auth.deleteCalls, 1);
      expect(find.byType(SettingsPage), findsOneWidget);

      auth.gate!.complete();
      await settle(tester);
      expect(auth.deleteCalls, 1);
    });

    testWidgets('while it runs, shows "Deleting..." and ignores both buttons',
        (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await openSheet(tester);

      await tester.tap(deleteButton);
      await settle(tester);

      expect(deletingButton, findsOneWidget);
      expect(deleteButton, findsNothing);

      await tester.tap(keepButton);
      await tester.tap(deletingButton);
      await settle(tester);

      expect(find.text('Delete your account?'), findsOneWidget);
      expect(auth.deleteCalls, 1);

      auth.gate!.complete();
      await settle(tester);
    });

    testWidgets('while it runs, the sheet cannot be closed', (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await openSheet(tester);
      await tester.tap(deleteButton);
      await settle(tester);

      // A tap on the scrim.
      await tester.tapAt(const Offset(10, 10));
      await settle(tester);
      expect(find.text('Delete your account?'), findsOneWidget);

      // System back.
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('Delete your account?'), findsOneWidget);
      expect(find.byType(SettingsPage), findsOneWidget);

      auth.gate!.complete();
      await settle(tester);
    });

    testWidgets('on success closes the sheet, signs out and says what is next',
        (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await openSheet(tester);
      await tester.tap(deleteButton);
      await settle(tester);
      expect(find.text(_deletedMessage), findsNothing);

      auth.gate!.complete();
      await settle(tester);

      expect(find.text('Delete your account?'), findsNothing);
      expect(auth.deleteCalls, 1);
      expect(find.text('Account'), findsNothing);
      expect(
        ProviderScope.containerOf(tester.element(find.byType(SettingsPage)))
            .read(authProvider)
            .status,
        AuthStatus.unauthenticated,
      );
      expect(find.text(_deletedMessage), findsOneWidget);
    });

    testWidgets('on failure keeps the sheet open and shows why, above the buttons',
        (tester) async {
      auth.failWith = const AuthFailure(_failure);
      await pumpSettings(tester, auth);
      await openSheet(tester);
      expect(find.text(_failure), findsNothing);

      await tester.tap(deleteButton);
      await settle(tester);

      // The sheet is still open, still signed in, with the message above the
      // buttons in the red error line.
      expect(find.text('Delete your account?'), findsOneWidget);
      expect(find.text('Account'), findsOneWidget);
      expect(find.text(_failure), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text(_failure)).dy,
        lessThanOrEqualTo(tester.getTopLeft(keepButton).dy),
      );
      final tokens = Theme.of(tester.element(find.text(_failure)))
          .extension<TaskaraTokens>()!;
      final style = tester.widget<Text>(find.text(_failure)).style!;
      expect(style.color, tokens.red);
      expect(style.fontSize, TaskaraText.fieldError.fontSize);
      expect(style.fontWeight, TaskaraText.fieldError.fontWeight);
      expect(find.text(_deletedMessage), findsNothing);

      // The buttons work again.
      expect(deleteButton, findsOneWidget);
      expect(deletingButton, findsNothing);
    });

    testWidgets('after a failure it can be tried again, and then succeeds',
        (tester) async {
      auth.failWith = const AuthFailure(_failure);
      await pumpSettings(tester, auth);
      await openSheet(tester);
      await tester.tap(deleteButton);
      await settle(tester);
      expect(find.text(_failure), findsOneWidget);

      auth.failWith = null;
      await tester.tap(deleteButton);
      await settle(tester);

      expect(auth.deleteCalls, 2);
      expect(find.text('Delete your account?'), findsNothing);
      expect(find.text(_failure), findsNothing);
      expect(find.text('Account'), findsNothing);
    });

    testWidgets('after a failure, "Keep my account" still closes the sheet',
        (tester) async {
      auth.failWith = const AuthFailure(_failure);
      await pumpSettings(tester, auth);
      await openSheet(tester);
      await tester.tap(deleteButton);
      await settle(tester);

      await tester.tap(keepButton);
      await settle(tester);

      expect(find.text('Delete your account?'), findsNothing);
      expect(auth.deleteCalls, 1);
      expect(find.text('Account'), findsOneWidget);
    });
  });
}
