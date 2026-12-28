// Supabase auth + sync wiring. Everything here is inert in offline mode:
// supabaseReadyProvider is false, so no client, no session, no sync service.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/sync/remote_api.dart';
import '../data/sync/sync_service.dart';
import 'providers.dart';
import 'settings_providers.dart';

/// True when main() found SUPABASE_URL / SUPABASE_ANON_KEY and Supabase.initialize
/// succeeded. Overridden in main(); false (offline mode) everywhere else, tests included.
final supabaseReadyProvider = Provider<bool>((ref) => false);

/// The Supabase client; null in offline mode.
final supabaseClientProvider = Provider<SupabaseClient?>(
  (ref) => ref.watch(supabaseReadyProvider) ? Supabase.instance.client : null,
);

/// Current session (null = signed out or offline mode).
final sessionProvider = StreamProvider<Session?>((ref) async* {
  final auth = ref.watch(supabaseClientProvider)?.auth;
  if (auth == null) {
    yield null;
    return;
  }
  yield auth.currentSession;
  await for (final change in auth.onAuthStateChange) {
    yield change.session;
  }
});

final signedInUidProvider =
    Provider<String?>((ref) => ref.watch(sessionProvider.select((s) => s.value?.user.id)));

final signedInEmailProvider =
    Provider<String?>((ref) => ref.watch(sessionProvider.select((s) => s.value?.user.email)));

/// Server access for the signed-in user; null when signed out or offline.
final remoteApiProvider = Provider<RemoteApi?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null || ref.watch(signedInUidProvider) == null) return null;
  return SupabaseRemoteApi(client);
});

/// The sync engine; null in offline mode or while signed out.
final syncServiceProvider = Provider<SyncService?>((ref) {
  final api = ref.watch(remoteApiProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  if (api == null || prefs == null) return null;
  final service = SyncService(db: ref.watch(databaseProvider), api: api, prefs: SharedSyncPrefs(prefs));
  service.start();
  ref.onDispose(service.dispose);
  Future.microtask(service.syncNow);
  return service;
});

final syncStatusProvider = StreamProvider<SyncStatus?>((ref) {
  final service = ref.watch(syncServiceProvider);
  return service?.statusStream ?? Stream.value(null);
});

/// Friendly text for a failed sign-in call. Never shows the raw error.
String authErrorMessage(Object error) {
  if (error is AuthRetryableFetchException) return 'No internet connection. Check it and try again.';
  if (error is AuthException) {
    final code = error.code ?? '';
    final msg = error.message.toLowerCase();
    if (error.statusCode == '429' || code.contains('rate_limit') || msg.contains('rate limit')) {
      return 'Too many attempts. Wait a minute and try again.';
    }
    if (code.contains('otp') || msg.contains('expired') || msg.contains('invalid')) {
      return 'That code is wrong or has expired.';
    }
    if (msg.contains('email')) return 'Enter a valid email address.';
    return 'Sign-in failed. Try again.';
  }
  final name = error.runtimeType.toString();
  if (name.contains('SocketException') || name.contains('ClientException')) {
    return 'No internet connection. Check it and try again.';
  }
  return 'Something went wrong. Try again.';
}

/// Sign-in actions used by the login screen and the Account tile.
class AuthActions {
  AuthActions(this._ref);

  final Ref _ref;

  GoTrueClient get _auth => _ref.read(supabaseClientProvider)!.auth;

  Future<void> sendCode(String email) =>
      _auth.signInWithOtp(email: email.trim(), shouldCreateUser: true);

  Future<void> verifyCode(String email, String code) async {
    await _auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.email);
  }

  /// Last sync before sign-out. True when everything reached the server (or there is
  /// nothing to sync); false when offline, failed or slower than [timeout].
  Future<bool> pushPending({Duration timeout = const Duration(seconds: 8)}) async {
    final service = _ref.read(syncServiceProvider);
    if (service == null) return true;
    try {
      await service.syncNow().timeout(timeout);
    } catch (_) {
      return false;
    }
    return service.status.phase == SyncPhase.idle && service.status.message == null;
  }

  Future<void> signOut() async {
    await _ref.read(syncServiceProvider)?.onSignedOut();
    await _auth.signOut();
  }
}

final authActionsProvider = Provider<AuthActions>(AuthActions.new);
