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
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/sheet/sheet_pieces.dart';

/// A signed-in user whose sign-out is counted, and which waits for [gate] when
/// there is one, as slow storage would.
class FakeAuth extends AuthNotifier {
  int signOutCalls = 0;
  Completer<void>? gate;

  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        displayName: 'Test',
        email: 'test@example.com',
      );

  @override
  Future<void> signOut() async {
    signOutCalls++;
    await gate?.future;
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
/// row.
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
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pump();
}

/// The Sign out row, which shares its words with the sheet's button.
Finder get signOutRow => find.descendant(
      of: find.byType(SettingsPage),
      matching: find.text('Sign out'),
    );

/// The sheet's primary button.
Finder get signOutButton => find.widgetWithText(SheetActionButton, 'Sign out');

void main() {
  late FakeAuth auth;

  setUp(() => auth = FakeAuth());

  group('the Sign out row', () {
    testWidgets('opens the confirmation and signs nothing out yet',
        (tester) async {
      await pumpSettings(tester, auth);
      expect(find.text('Sign out?'), findsNothing);

      await tester.tap(signOutRow);
      await settle(tester);

      expect(find.text('Sign out?'), findsOneWidget);
      expect(
        find.text('Your tasks stay on this phone. Sign in again to back them up.'),
        findsOneWidget,
      );
      expect(signOutButton, findsOneWidget);
      expect(find.text('Stay signed in'), findsOneWidget);
      expect(auth.signOutCalls, 0);
    });

    testWidgets('"Stay signed in" closes it without signing out',
        (tester) async {
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);

      await tester.tap(find.text('Stay signed in'));
      await settle(tester);

      expect(find.text('Sign out?'), findsNothing);
      expect(auth.signOutCalls, 0);
      // Still signed in: the Account group is still on the page.
      expect(find.text('Account'), findsOneWidget);
      expect(signOutRow, findsOneWidget);
    });

    testWidgets('a tap outside the sheet closes it without signing out',
        (tester) async {
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);

      await tester.tapAt(const Offset(10, 10));
      await settle(tester);

      expect(find.text('Sign out?'), findsNothing);
      expect(auth.signOutCalls, 0);
    });

    testWidgets('"Sign out" closes the sheet and signs out, once',
        (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);

      await tester.tap(signOutButton);
      await settle(tester);

      // The sheet is gone while the sign-out is still running.
      expect(find.text('Sign out?'), findsNothing);
      expect(auth.signOutCalls, 1);
      expect(find.text('Account'), findsOneWidget);

      auth.gate!.complete();
      await settle(tester);

      expect(auth.signOutCalls, 1);
      expect(find.text('Account'), findsNothing);
    });

    testWidgets('"Sign out" tapped twice signs out once', (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);

      // Both taps arrive before the sheet has had a frame to close in.
      await tester.tap(signOutButton);
      await tester.tap(signOutButton, warnIfMissed: false);
      await settle(tester);

      expect(auth.signOutCalls, 1);
      expect(find.text('Sign out?'), findsNothing);
      // The page under the sheet was not closed by the second tap.
      expect(find.byType(SettingsPage), findsOneWidget);

      auth.gate!.complete();
      await settle(tester);
      expect(auth.signOutCalls, 1);
    });

    testWidgets('the button run twice before the sheet has gone signs out once',
        (tester) async {
      auth.gate = Completer<void>();
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);

      // A closing sheet is deaf to taps, so the second press is made by hand,
      // with no frame between the two.
      final press = tester.widget<SheetActionButton>(signOutButton).onTap!;
      press();
      press();
      await settle(tester);

      expect(auth.signOutCalls, 1);
      expect(find.byType(SettingsPage), findsOneWidget);

      auth.gate!.complete();
      await settle(tester);
    });

    testWidgets('can be used again after "Stay signed in"', (tester) async {
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);
      await tester.tap(find.text('Stay signed in'));
      await settle(tester);

      await tester.tap(signOutRow);
      await settle(tester);
      expect(find.text('Sign out?'), findsOneWidget);

      await tester.tap(signOutButton);
      await settle(tester);
      expect(auth.signOutCalls, 1);
    });

    testWidgets('"Stay signed in" is in the muted text colour, not red',
        (tester) async {
      await pumpSettings(tester, auth);
      await tester.tap(signOutRow);
      await settle(tester);

      final tokens = Theme.of(tester.element(find.text('Sign out?')))
          .extension<TaskaraTokens>()!;
      final style = tester.widget<Text>(find.text('Stay signed in')).style!;
      expect(style.color, tokens.mut);
      expect(style.color, isNot(tokens.red));
    });
  });
}
