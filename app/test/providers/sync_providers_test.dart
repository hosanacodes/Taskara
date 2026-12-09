import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taskara/providers/auth_providers.dart';
import 'package:taskara/providers/sync_providers.dart';
import 'package:taskara/services/sync_service.dart';

/// A signed-in user, so that a sync runs. A test moves the auth state on with
/// [become], as sign-out, sign-in and a token refresh do.
class _SignedIn extends AuthNotifier {
  @override
  AuthState build() => const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
      );

  void become(AuthState next) => state = next;
}

/// Finishes each sync with the result the test queued, when the test says so.
class _FakeSyncService extends Fake implements SyncService {
  final _pending = <Completer<ServiceSyncResult>>[];

  /// The sync that has started and not yet finished.
  Completer<ServiceSyncResult> get running => _pending.last;

  @override
  Future<ServiceSyncResult> sync(String userId) {
    final completer = Completer<ServiceSyncResult>();
    _pending.add(completer);
    return completer.future;
  }
}

void main() {
  late _FakeSyncService service;
  late ProviderContainer container;

  SyncNotifier notifier() => container.read(syncStatusProvider.notifier);
  SyncState state() => container.read(syncStatusProvider);

  /// Runs one sync that ends with [result], and waits for it to land.
  Future<void> syncEndingWith(ServiceSyncResult result) async {
    final done = notifier().sync();
    service.running.complete(result);
    await done;
  }

  setUp(() {
    service = _FakeSyncService();
    container = ProviderContainer(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        syncServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(container.dispose);
  });

  test('has no last sync time before the first sync', () {
    expect(state().status, SyncStatus.idle);
    expect(state().lastSyncedAt, isNull);
  });

  test('a successful sync records when it finished', () async {
    final before = DateTime.now();
    await syncEndingWith(ServiceSyncResult.synced);

    expect(state().status, SyncStatus.idle);
    expect(state().lastSyncedAt, isNotNull);
    expect(state().lastSyncedAt!.isBefore(before), isFalse);
  });

  test('keeps the last sync time while syncing', () async {
    await syncEndingWith(ServiceSyncResult.synced);
    final last = state().lastSyncedAt;

    final done = notifier().sync();
    expect(state().status, SyncStatus.syncing);
    expect(state().lastSyncedAt, last);

    service.running.complete(ServiceSyncResult.synced);
    await done;
  });

  test('keeps the last sync time when the phone is offline', () async {
    await syncEndingWith(ServiceSyncResult.synced);
    final last = state().lastSyncedAt;

    await syncEndingWith(ServiceSyncResult.offline);

    expect(state().status, SyncStatus.offline);
    expect(state().lastSyncedAt, last);
  });

  test('keeps the last sync time when a sync fails', () async {
    await syncEndingWith(ServiceSyncResult.synced);
    final last = state().lastSyncedAt;

    await syncEndingWith(ServiceSyncResult.error);

    expect(state().status, SyncStatus.error);
    expect(state().errorMessage, isNotNull);
    expect(state().lastSyncedAt, last);
  });

  test('keeps the last sync time when the sync throws', () async {
    await syncEndingWith(ServiceSyncResult.synced);
    final last = state().lastSyncedAt;

    final done = notifier().sync();
    service.running.completeError(StateError('boom'));
    await done;

    expect(state().status, SyncStatus.error);
    expect(state().lastSyncedAt, last);
  });

  test('has no last sync time when the first sync does not succeed', () async {
    await syncEndingWith(ServiceSyncResult.offline);
    expect(state().lastSyncedAt, isNull);

    await syncEndingWith(ServiceSyncResult.error);
    expect(state().lastSyncedAt, isNull);
  });

  test('the time moves on only when a later sync succeeds', () async {
    await syncEndingWith(ServiceSyncResult.synced);
    final first = state().lastSyncedAt!;

    await syncEndingWith(ServiceSyncResult.error);
    expect(state().lastSyncedAt, first);

    await Future<void>.delayed(const Duration(milliseconds: 5));
    await syncEndingWith(ServiceSyncResult.synced);

    expect(state().status, SyncStatus.idle);
    expect(state().lastSyncedAt!.isAfter(first), isTrue);
  });

  group('when the user signs out', () {
    void authBecomes(AuthState next) {
      (container.read(authProvider.notifier) as _SignedIn).become(next);
    }

    test('the status returns to its starting state', () async {
      await syncEndingWith(ServiceSyncResult.synced);
      expect(state().lastSyncedAt, isNotNull);

      authBecomes(const AuthState.unauthenticated());

      expect(state().status, SyncStatus.idle);
      expect(state().lastSyncedAt, isNull);
      expect(state().errorMessage, isNull);
      expect(state().pendingCount, 0);
    });

    test('a failed status goes too, with its message', () async {
      await syncEndingWith(ServiceSyncResult.synced);
      await syncEndingWith(ServiceSyncResult.error);
      expect(state().status, SyncStatus.error);
      expect(state().lastSyncedAt, isNotNull);

      authBecomes(const AuthState.unauthenticated());

      expect(state().status, SyncStatus.idle);
      expect(state().errorMessage, isNull);
      expect(state().lastSyncedAt, isNull);
    });

    test('an offline status goes too', () async {
      await syncEndingWith(ServiceSyncResult.synced);
      await syncEndingWith(ServiceSyncResult.offline);
      expect(state().status, SyncStatus.offline);
      expect(state().lastSyncedAt, isNotNull);

      authBecomes(const AuthState.unauthenticated());

      expect(state().status, SyncStatus.idle);
      expect(state().lastSyncedAt, isNull);
    });

    test('the next account starts with no last sync time', () async {
      await syncEndingWith(ServiceSyncResult.synced);

      authBecomes(const AuthState.unauthenticated());
      authBecomes(const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-2',
      ));

      expect(state().status, SyncStatus.idle);
      expect(state().lastSyncedAt, isNull);
    });

    test('a refreshed token keeps the last sync time', () async {
      await syncEndingWith(ServiceSyncResult.synced);
      final last = state().lastSyncedAt;

      authBecomes(const AuthState(
        status: AuthStatus.authenticated,
        userId: 'user-1',
        accessToken: 'a new token',
      ));

      expect(state().lastSyncedAt, last);
    });
  });
}
