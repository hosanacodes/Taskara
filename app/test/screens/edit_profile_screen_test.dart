import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/category_providers.dart';
import 'package:taskara/providers/notification_providers.dart';
import 'package:taskara/router/app_router.dart';
import 'package:taskara/screens/settings/edit_profile_screen.dart';
import 'package:taskara/screens/settings/settings_page.dart';
import 'package:taskara/theme/app_theme.dart';
import 'package:taskara/theme/taskara_text.dart';
import 'package:taskara/theme/taskara_tokens.dart';
import 'package:taskara/widgets/taskara/settings/settings_pieces.dart';

const _updated = 'Your profile was updated.';
const _wrongPassword = 'Your current password is incorrect.';
const _tooShort = 'Your new password must be at least 8 characters.';
const _currentMissing = 'Enter your current password.';
const _newMissing = 'Enter a new password.';
const _saveFailed = 'Could not save. Check your connection and try again.';

const _signedIn = AuthState(
  status: AuthStatus.authenticated,
  userId: 'user-1',
  displayName: 'Test',
  email: 'test@example.com',
  hasPassword: true,
);

/// A signed-in user whose profile calls are recorded in [calls]. Each can wait
/// for a gate, as a slow connection would, and then fail, as a refusing server
/// would; a successful name change is put on the state as the real one does.
class FakeAuth extends AuthNotifier {
  FakeAuth([this.initial = _signedIn]);

  final AuthState initial;
  final calls = <String>[];

  Completer<void>? loadGate;
  Completer<void>? nameGate;
  Completer<void>? passwordGate;

  /// What loading the profile brings, when it is not just what is stored.
  AuthState? loaded;
  AuthFailure? nameFailure;
  AuthFailure? passwordFailure;

  @override
  AuthState build() => initial;

  @override
  Future<void> loadProfile() async {
    calls.add('load');
    await loadGate?.future;
    final brought = loaded;
    if (brought != null) state = brought;
  }

  @override
  Future<void> updateName(String name) async {
    calls.add('name:$name');
    await nameGate?.future;
    final failure = nameFailure;
    if (failure != null) throw failure;
    state = state.copyWith(displayName: name);
  }

  @override
  Future<void> changePassword(String current, String next) async {
    calls.add('password:$current>$next');
    await passwordGate?.future;
    final failure = passwordFailure;
    if (failure != null) throw failure;
  }
}

/// A save whose answer, and the keeping of the name on the device after it,
/// come between two frames, so that the screen goes back in the very frame
/// that follows the change of the state.
class SlowSaveAuth extends FakeAuth {
  @override
  Future<void> updateName(String name) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await super.updateName(name);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// Puts [next] on the state, as a sign-in or a sign-out would.
  void put(AuthState next) => state = next;
}

/// Lets a page slide in or out and a snackbar settle.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

/// Opens the Edit profile screen for [auth] over a "Settings page" stand-in, so
/// that going back can be seen, on the mockups' 390 x 844 window.
Future<void> openProfile(WidgetTester tester, FakeAuth auth) async {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(tester.view.resetViewInsets);

  final router = GoRouter(
    initialLocation: AppRoutes.settings,
    routes: [
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('Settings page'))),
      ),
      GoRoute(
        path: AppRoutes.settingsProfile,
        builder: (context, state) => const EditProfileScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [authProvider.overrideWith(() => auth)],
      child: MaterialApp.router(
        routerConfig: router,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
      ),
    ),
  );
  await tester.pump();
  router.push(AppRoutes.settingsProfile);
  await settle(tester);
}

/// A field of the screen, by its label.
Finder field(String label) => find.widgetWithText(SettingsField, label);

Finder input(String label) =>
    find.descendant(of: field(label), matching: find.byType(TextField));

String textOf(WidgetTester tester, String label) =>
    tester.widget<TextField>(input(label)).controller!.text;

/// The error line under a field, or null.
String? errorOf(WidgetTester tester, String label) =>
    tester.widget<SettingsField>(field(label)).error;

Finder get saveButton => find.byType(SettingsPrimaryButton);

bool canSave(WidgetTester tester) =>
    tester.widget<SettingsPrimaryButton>(saveButton).onTap != null;

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.enterText(input(label), text);
  await tester.pump();
}

Future<void> save(WidgetTester tester) async {
  await tester.tap(find.text('Save changes'));
  await settle(tester);
}

void main() {
  late FakeAuth auth;

  setUp(() => auth = FakeAuth());

  group('the screen', () {
    testWidgets('is drawn as the mockups have it, filled from the state',
        (tester) async {
      await openProfile(tester, auth);

      expect(find.text('Edit profile'), findsOneWidget);
      expect(find.text('Name'), findsOneWidget);
      expect(textOf(tester, 'Name'), 'Test');
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('test@example.com'), findsOneWidget);
      expect(find.text('Your email cannot be changed'), findsOneWidget);
      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('Current password'), findsOneWidget);
      expect(textOf(tester, 'Current password'), isEmpty);
      expect(find.text('Enter your current password'), findsOneWidget);
      expect(find.text('New password'), findsOneWidget);
      expect(textOf(tester, 'New password'), isEmpty);
      expect(find.text('At least 8 characters'), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);

      // The email is shown, not edited: it is no input.
      expect(
        find.descendant(of: field('Email'), matching: find.byType(TextField)),
        findsNothing,
      );
      // Only the name and the two passwords are inputs.
      expect(find.byType(TextField), findsNWidgets(3));
    });

    testWidgets(
        'the Current password placeholder is drawn like the New password one, '
        'goes when typing, and the eye still shows the text', (tester) async {
      await openProfile(tester, auth);

      TextField box(String label) => tester.widget<TextField>(input(label));
      double hintOpacity(String label, String hint) => tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.descendant(
                    of: field(label),
                    matching: find.text(hint),
                  ),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;

      const placeholder = 'Enter your current password';
      final current = box('Current password').decoration!;
      final next = box('New password').decoration!;
      expect(current.hintText, placeholder);
      expect(current.hintStyle, isNotNull);
      expect(current.hintStyle, next.hintStyle);
      expect(hintOpacity('Current password', placeholder), 1);

      await type(tester, 'Current password', 'abc');
      await tester.pump(const Duration(seconds: 1));
      expect(hintOpacity('Current password', placeholder), 0);
      // The other field's placeholder is not touched.
      expect(hintOpacity('New password', 'At least 8 characters'), 1);

      await type(tester, 'Current password', '');
      await tester.pump(const Duration(seconds: 1));
      expect(hintOpacity('Current password', placeholder), 1);

      // The eye on this field shows and hides what was typed.
      await type(tester, 'Current password', 'abc');
      final eye = find.descendant(
        of: field('Current password'),
        matching: find.byType(InkResponse),
      );
      expect(box('Current password').obscureText, isTrue);
      await tester.tap(eye);
      await tester.pump();
      expect(box('Current password').obscureText, isFalse);
      expect(textOf(tester, 'Current password'), 'abc');
      await tester.tap(eye);
      await tester.pump();
      expect(box('Current password').obscureText, isTrue);
      expect(box('New password').obscureText, isTrue);
    });

    testWidgets('asks the server about the profile once, on opening',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');
      await type(tester, 'Current password', 'x');

      expect(auth.calls, ['load']);
    });

    testWidgets('has no bottom navigation', (tester) async {
      await openProfile(tester, auth);

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BottomNavigationBar), findsNothing);
    });

    testWidgets('hides the password section when the account has no password',
        (tester) async {
      await openProfile(
        tester,
        FakeAuth(_signedIn.copyWith(hasPassword: false)),
      );

      expect(find.text('Change password'), findsNothing);
      expect(find.text('Current password'), findsNothing);
      expect(find.text('New password'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Save changes'), findsOneWidget);
    });

    testWidgets('shows the password section when it is not known',
        (tester) async {
      await openProfile(
        tester,
        FakeAuth(const AuthState(
          status: AuthStatus.authenticated,
          userId: 'user-1',
          displayName: 'Test',
          email: 'test@example.com',
        )),
      );

      expect(find.text('Change password'), findsOneWidget);
      expect(find.text('Current password'), findsOneWidget);
      expect(find.text('New password'), findsOneWidget);
    });

    testWidgets('hides the section once the server says there is no password',
        (tester) async {
      final unknown = FakeAuth(const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        displayName: 'Test',
        email: 'test@example.com',
      ))
        ..loadGate = Completer<void>()
        ..loaded = _signedIn.copyWith(hasPassword: false);
      await openProfile(tester, unknown);
      expect(find.text('Change password'), findsOneWidget);

      unknown.loadGate!.complete();
      await settle(tester);

      expect(find.text('Change password'), findsNothing);
    });

    testWidgets('shows an error in the category sheet\'s style', (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Current password', 'old-password');
      await save(tester);

      final tokens = Theme.of(tester.element(find.text(_newMissing)))
          .extension<TaskaraTokens>()!;
      final style = tester.widget<Text>(find.text(_newMissing)).style!;
      expect(style.color, tokens.red);
      expect(style.fontSize, TaskaraText.fieldError.fontSize);
      expect(style.fontWeight, TaskaraText.fieldError.fontWeight);
    });
  });

  group('Save changes', () {
    testWidgets('can be tapped only once something has changed',
        (tester) async {
      await openProfile(tester, auth);
      expect(canSave(tester), isFalse);

      // The same name, with room round it, is no change.
      await type(tester, 'Name', '  Test  ');
      expect(canSave(tester), isFalse);

      // An empty name is no change worth saving.
      await type(tester, 'Name', '   ');
      expect(canSave(tester), isFalse);

      await type(tester, 'Name', 'Ada');
      expect(canSave(tester), isTrue);

      await type(tester, 'Name', 'Test');
      expect(canSave(tester), isFalse);

      // Text in either password field is a change.
      await type(tester, 'Current password', 'x');
      expect(canSave(tester), isTrue);
      await type(tester, 'Current password', '');
      expect(canSave(tester), isFalse);
      await type(tester, 'New password', 'x');
      expect(canSave(tester), isTrue);
    });

    testWidgets('does nothing when tapped with nothing changed',
        (tester) async {
      await openProfile(tester, auth);

      await save(tester);

      expect(auth.calls, ['load']);
      expect(find.byType(EditProfileScreen), findsOneWidget);
    });

    testWidgets('ignores taps while it is saving', (tester) async {
      auth.nameGate = Completer<void>();
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');

      await tester.tap(find.text('Save changes'));
      await tester.pump();
      // The spinner has taken the label's place.
      expect(find.text('Save changes'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(SettingsPrimaryButton));
      await tester.pump();
      await tester.tap(find.byType(SettingsPrimaryButton));
      await tester.pump();

      expect(auth.calls, ['load', 'name:Ada']);

      auth.nameGate!.complete();
      await settle(tester);
      expect(auth.calls, ['load', 'name:Ada']);
      expect(find.byType(EditProfileScreen), findsNothing);
    });
  });

  group('what is checked before the server is asked', () {
    testWidgets('only the current password: asks for the new one',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');
      await type(tester, 'Current password', 'old-password');

      await save(tester);

      expect(errorOf(tester, 'New password'), _newMissing);
      expect(errorOf(tester, 'Current password'), isNull);
      expect(errorOf(tester, 'Name'), isNull);
      expect(find.text(_newMissing), findsOneWidget);
      // Nothing was saved, not even the name.
      expect(auth.calls, ['load']);
      expect(find.byType(EditProfileScreen), findsOneWidget);
    });

    testWidgets('only the new password: asks for the current one',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'New password', 'new-password');

      await save(tester);

      expect(errorOf(tester, 'Current password'), _currentMissing);
      expect(errorOf(tester, 'New password'), isNull);
      expect(find.text(_currentMissing), findsOneWidget);
      expect(auth.calls, ['load']);
    });

    testWidgets('a new password of 7 characters is refused under New password',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');
      await type(tester, 'Current password', 'old-password');
      await type(tester, 'New password', '1234567');

      await save(tester);

      expect(errorOf(tester, 'New password'), _tooShort);
      expect(errorOf(tester, 'Current password'), isNull);
      expect(auth.calls, ['load']);
    });

    testWidgets('8 characters are enough', (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Current password', 'old-password');
      await type(tester, 'New password', '12345678');

      await save(tester);

      expect(auth.calls, ['load', 'password:old-password>12345678']);
    });

    testWidgets('characters are counted as the server counts them',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Current password', 'old-password');
      // Eight 16-bit units, but four characters.
      await type(tester, 'New password', '😀😀😀😀');

      await save(tester);

      expect(errorOf(tester, 'New password'), _tooShort);
      expect(auth.calls, ['load']);
    });

    testWidgets('an error line goes when its own field changes',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'New password', 'new-password');
      await save(tester);
      expect(errorOf(tester, 'Current password'), _currentMissing);

      // Typing elsewhere leaves it.
      await type(tester, 'New password', 'new-password-2');
      expect(errorOf(tester, 'Current password'), _currentMissing);

      await type(tester, 'Current password', 'o');
      expect(errorOf(tester, 'Current password'), isNull);
      expect(find.text(_currentMissing), findsNothing);
    });
  });

  group('when the server refuses', () {
    testWidgets('a name it will not take is shown under Name, and nothing else '
        'is tried', (tester) async {
      auth.nameFailure = const AuthFailure('Name is too long.');
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');
      await type(tester, 'Current password', 'old-password');
      await type(tester, 'New password', 'new-password');

      await save(tester);

      expect(errorOf(tester, 'Name'), 'Name is too long.');
      expect(errorOf(tester, 'Current password'), isNull);
      expect(errorOf(tester, 'New password'), isNull);
      expect(auth.calls, ['load', 'name:Ada']);
      expect(find.byType(EditProfileScreen), findsOneWidget);
      expect(find.text(_updated), findsNothing);
    });

    testWidgets('a wrong current password is shown under Current password',
        (tester) async {
      auth.passwordFailure = const AuthFailure(_wrongPassword);
      await openProfile(tester, auth);
      await type(tester, 'Current password', 'wrong-password');
      await type(tester, 'New password', 'new-password');

      await save(tester);

      expect(errorOf(tester, 'Current password'), _wrongPassword);
      expect(errorOf(tester, 'New password'), isNull);
      expect(errorOf(tester, 'Name'), isNull);
      expect(find.byType(EditProfileScreen), findsOneWidget);
      expect(find.text(_updated), findsNothing);
      // The fields keep what was typed, and Save can be tried again.
      expect(textOf(tester, 'Current password'), 'wrong-password');
      expect(canSave(tester), isTrue);
    });

    testWidgets('the server\'s own word on a short password goes under New '
        'password', (tester) async {
      auth.passwordFailure = const AuthFailure(_tooShort);
      await openProfile(tester, auth);
      await type(tester, 'Current password', 'old-password');
      await type(tester, 'New password', 'new-password');

      await save(tester);

      expect(errorOf(tester, 'New password'), _tooShort);
      expect(errorOf(tester, 'Current password'), isNull);
    });

    testWidgets('any other refusal goes under Current password',
        (tester) async {
      for (final message in ['This account signs in with Google.', _saveFailed]) {
        auth = FakeAuth()..passwordFailure = AuthFailure(message);
        await openProfile(tester, auth);
        await type(tester, 'Current password', 'old-password');
        await type(tester, 'New password', 'new-password');

        await save(tester);

        expect(errorOf(tester, 'Current password'), message);
        expect(errorOf(tester, 'New password'), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a name saved with a password that failed stays open, with the '
        'name shown as saved', (tester) async {
      auth.passwordFailure = const AuthFailure(_wrongPassword);
      await openProfile(tester, auth);
      await type(tester, 'Name', '  Ada Lovelace ');
      await type(tester, 'Current password', 'wrong-password');
      await type(tester, 'New password', 'new-password');

      await save(tester);

      // The name went first, then the password.
      expect(auth.calls, [
        'load',
        'name:Ada Lovelace',
        'password:wrong-password>new-password',
      ]);
      expect(find.byType(EditProfileScreen), findsOneWidget);
      expect(find.text(_updated), findsNothing);
      expect(errorOf(tester, 'Current password'), _wrongPassword);
      expect(errorOf(tester, 'Name'), isNull);

      // The name is shown as it was saved, trimmed, and is now the account's:
      // with the passwords emptied there is nothing left to save.
      expect(textOf(tester, 'Name'), 'Ada Lovelace');
      await type(tester, 'Current password', '');
      await type(tester, 'New password', '');
      expect(canSave(tester), isFalse);
    });
  });

  group('when everything is saved', () {
    testWidgets('a changed name goes back to Settings and says so',
        (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Name', '  Ada Lovelace ');

      await save(tester);

      expect(auth.calls, ['load', 'name:Ada Lovelace']);
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.text('Settings page'), findsOneWidget);
      expect(find.text(_updated), findsOneWidget);
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.behavior, SnackBarBehavior.floating);
    });

    testWidgets('a changed password goes back and says so', (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Current password', 'old-password');
      await type(tester, 'New password', 'new-password');

      await save(tester);

      expect(auth.calls, ['load', 'password:old-password>new-password']);
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.text(_updated), findsOneWidget);
    });

    testWidgets('both are saved, the name first', (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');
      await type(tester, 'Current password', 'old-password');
      await type(tester, 'New password', 'new-password');

      await save(tester);

      expect(auth.calls, [
        'load',
        'name:Ada',
        'password:old-password>new-password',
      ]);
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.text(_updated), findsOneWidget);
    });

    testWidgets('a password is sent as typed, spaces and all', (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Current password', ' old password ');
      await type(tester, 'New password', ' new password ');

      await save(tester);

      expect(auth.calls.last, 'password: old password > new password ');
    });

    testWidgets('leaving with unsaved changes does not ask', (tester) async {
      await openProfile(tester, auth);
      await type(tester, 'Name', 'Ada');
      await type(tester, 'Current password', 'x');

      await tester.tap(find.descendant(
        of: find.byType(SettingsScreenHeader),
        matching: find.byType(InkWell),
      ));
      await settle(tester);

      // Straight back to Settings: no question, and nothing saved.
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.text('Settings page'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text(_updated), findsNothing);
      expect(auth.calls, ['load']);
    });
  });

  group('what the server says about the name', () {
    final brought = _signedIn.copyWith(
      displayName: 'Server Name',
      email: 'server@example.com',
    );

    testWidgets('replaces the shown name when it has not been edited, and '
        'fills in the email', (tester) async {
      final bare = FakeAuth(const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        hasPassword: true,
      ))
        ..loadGate = Completer<void>()
        ..loaded = brought;
      await openProfile(tester, bare);
      expect(textOf(tester, 'Name'), isEmpty);
      expect(find.text('server@example.com'), findsNothing);

      bare.loadGate!.complete();
      await settle(tester);

      expect(textOf(tester, 'Name'), 'Server Name');
      expect(find.text('server@example.com'), findsOneWidget);
      // What the server said is the account's name: nothing to save.
      expect(canSave(tester), isFalse);
    });

    testWidgets('does not replace a name the person has started editing',
        (tester) async {
      auth
        ..loadGate = Completer<void>()
        ..loaded = brought;
      await openProfile(tester, auth);
      await type(tester, 'Name', 'My own');

      auth.loadGate!.complete();
      await settle(tester);

      expect(textOf(tester, 'Name'), 'My own');
      // The email still arrives.
      expect(find.text('server@example.com'), findsOneWidget);
      expect(canSave(tester), isTrue);
    });
  });

  group('with the keyboard open', () {
    testWidgets('the lower fields and the button can be scrolled above it',
        (tester) async {
      await openProfile(tester, auth);
      // A keyboard 336 tall, on a 844 window.
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pump();
      const clear = 844.0 - 336.0;

      await tester.scrollUntilVisible(
        find.text('Save changes'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(tester.getRect(saveButton).bottom, lessThanOrEqualTo(clear));
      expect(tester.getRect(field('New password')).bottom, lessThanOrEqualTo(clear));

      // And the top is still there to scroll back to.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000));
      await settle(tester);
      expect(find.text('Edit profile'), findsOneWidget);
      expect(tester.getRect(field('Name')).top, greaterThan(0));
    });

    testWidgets('a field being typed in comes into view above the keyboard',
        (tester) async {
      await openProfile(tester, auth);
      // The field is tapped with no keyboard up; the keyboard then slides in
      // over the lower part of the screen.
      await tester.tap(input('New password'));
      await tester.pump();
      expect(tester.getRect(field('New password')).bottom, greaterThan(508));
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await settle(tester);

      expect(
        tester.getRect(field('New password')).bottom,
        lessThanOrEqualTo(844.0 - 336.0),
      );
    });
  });

  group('the Edit link on the Settings page', () {
    testWidgets('opens the Edit profile screen', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 2600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final router = GoRouter(
        initialLocation: AppRoutes.settings,
        routes: [
          GoRoute(
            path: AppRoutes.settings,
            builder: (context, state) =>
                const Scaffold(body: SettingsPage()),
          ),
          GoRoute(
            path: AppRoutes.settingsProfile,
            builder: (context, state) => const Text('Edit profile placeholder'),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            authProvider.overrideWith(() => FakeAuth()),
            categoriesProvider.overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Edit profile placeholder'), findsNothing);

      await tester.tap(find.text('Edit'));
      await settle(tester);

      expect(find.text('Edit profile placeholder'), findsOneWidget);
    });
  });

  group('the route', () {
    testWidgets('is outside the shell, and a signed-out user goes to the '
        'sign-in page', (tester) async {
      late BuildContext context;
      await tester.pumpWidget(Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }));

      Future<List<String>> resolve(AuthState state) async {
        final container = ProviderContainer(
          overrides: [authProvider.overrideWith(() => FakeAuth(state))],
        );
        addTearDown(container.dispose);
        // The router reads the auth state when it first resolves a location.
        container.read(authProvider);
        final router = container.read(appRouterProvider)
          ..go(AppRoutes.settingsProfile);
        final matches = await router.routeInformationParser
            .parseRouteInformationWithDependencies(
          router.routeInformationProvider.value,
          context,
        );
        return [
          matches.uri.path,
          matches.matches.any((m) => m.route is ShellRoute).toString(),
        ];
      }

      expect(await resolve(_signedIn), [AppRoutes.settingsProfile, 'false']);
      expect(
        (await resolve(const AuthState.unauthenticated())).first,
        AppRoutes.login,
      );
    });
  });

  group('the real router', () {
    // The screen under another one of itself: nothing else is needed to see a
    // screen go back, and the Settings page would bring a dozen providers.
    Future<(SlowSaveAuth, GoRouter, ProviderContainer)> start(
      WidgetTester tester,
    ) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final slow = SlowSaveAuth();
      final container = ProviderContainer(
        overrides: [authProvider.overrideWith(() => slow)],
      );
      addTearDown(container.dispose);
      container.read(authProvider);
      final router = container.read(appRouterProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
          ),
        ),
      );
      router.go(AppRoutes.settingsProfile);
      await settle(tester);
      router.push(AppRoutes.settingsProfile);
      await settle(tester);
      return (slow, router, container);
    }

    int depth(GoRouter router) =>
        router.routerDelegate.currentConfiguration.matches.length;

    testWidgets('does not bring the screen back after a save', (tester) async {
      // A saved name is a change of the auth state. The router once took every
      // such change as a reason to read its location again, and that put the
      // screen it had just left back on top.
      final (slow, router, _) = await start(tester);
      expect(depth(router), 2);
      expect(slow.calls.where((c) => c == 'load'), hasLength(2));

      await type(tester, 'Name', 'New name');
      await save(tester);

      expect(slow.calls, contains('name:New name'));
      expect(depth(router), 1);
      expect(slow.calls.where((c) => c == 'load'), hasLength(2));
    });

    testWidgets('reads its location again only when the sign-in status '
        'changes', (tester) async {
      final (slow, router, _) = await start(tester);
      var reads = 0;
      router.routeInformationProvider.addListener(() => reads++);

      slow.put(_signedIn.copyWith(displayName: 'Another name'));
      await tester.pump();
      expect(reads, 0);

      slow.put(const AuthState.unauthenticated());
      await tester.pump();
      expect(reads, greaterThan(0));
    });
  });
}
