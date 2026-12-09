import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:parse_server_sdk_flutter/parse_server_sdk_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../back4app_config.dart';
import 'cloud_sync.dart';
import 'data.dart';

// ============================================================
// EVOLVE — AUTH  (Back4App / Parse Server)
//
// • initBackend()  → call once in main(), before runApp
// • authProvider   → AuthState (loading / signedOut / signedIn / guest)
// • AuthN actions  → signIn, register, sendReset, signOut, continueAsGuest
//
// Every action that can fail returns a human-readable error String?
// (null = success), so the UI never has to know about Parse codes.
//
// Needs: back4app_config.dart (Back4AppConfig, backendReadyProvider)
//        parse_server_sdk_flutter, shared_preferences (already in pubspec)
// ============================================================

/// Initialises Parse. Returns true when the cloud is available.
/// The app keeps working offline (guest mode) when this returns false.
Future<bool> initBackend() async {
  try {
    if (!await Back4AppConfig.load()) return false;
    await Parse().initialize(
      Back4AppConfig.applicationId,
      Back4AppConfig.serverUrl,
      clientKey: Back4AppConfig.clientKey,
      autoSendSessionId: true,
      debug: false,
    );
    return true;
  } catch (error, stackTrace) {
    debugPrint('EVOLVE: Parse initialisation failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    return false;
  }
}

enum AuthStatus { loading, signedOut, signedIn, guest }

@immutable
class AuthState {
  final AuthStatus status;
  final String email;
  final String displayName;
  final bool dataLoaded;

  const AuthState(
    this.status, {
    this.email = '',
    this.displayName = '',
    this.dataLoaded = false,
  });
}

class AuthN extends Notifier<AuthState> {
  static const _guestKey = 'evolve.guest.v1';

  static const _notReady =
      'Cloud accounts are not set up on this build. Continue without an account for now.';
  static const _offline =
      'Could not reach the server. Check your connection and try again.';

  bool get _ready => ref.read(backendReadyProvider);

  @override
  AuthState build() {
    unawaited(_restore());
    return const AuthState(AuthStatus.loading);
  }

  // ---------------- Session restore ----------------

  Future<void> _restore() async {
    try {
      if (_ready) {
        final dynamic current = await ParseUser.currentUser();

        if (current is ParseUser && current.sessionToken != null) {
          ParseResponse? check;
          try {
            check = await ParseUser.getCurrentUserFromServer(
              current.sessionToken!,
            );
          } catch (error, stackTrace) {
            debugPrint('EVOLVE: session validation failed: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
          final code = check?.error?.code;
          final expired = check != null &&
              !check.success &&
              (code == 209 || code == 101); // invalid / expired session

          if (expired) {
            await current.logout();
          } else {
            // Valid, or the server was unreachable — restore the user cache.
            await _restoreSignedIn(current);
            return;
          }
        }
      }

      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(_guestKey) == true
          ? const AuthState(AuthStatus.guest)
          : const AuthState(AuthStatus.signedOut);
    } catch (error) {
      debugPrint('EVOLVE: session restore failed: $error');
      state = const AuthState(AuthStatus.signedOut);
    }
  }

  AuthState _fromUser(ParseUser user, {bool dataLoaded = true}) => AuthState(
        AuthStatus.signedIn,
        email: user.emailAddress ?? user.username ?? '',
        displayName: user.get<String>('displayName') ?? '',
        dataLoaded: dataLoaded,
      );

  Future<void> _restoreSignedIn(ParseUser user) async {
    state = _fromUser(user, dataLoaded: false);
    try {
      await ref.read(cloudSyncProvider.notifier).loadFromCloud(user);
    } catch (error, stackTrace) {
      debugPrint('EVOLVE: user data restore failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    state = _fromUser(user);
  }

  // ---------------- Actions ----------------

  /// Returns null on success, otherwise a message to show the user.
  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    if (!_ready) return _notReady;
    try {
      final user = ParseUser(email.trim().toLowerCase(), password, null);
      final response = await user.login();

      if (response.success && response.result is ParseUser) {
        await _setGuest(false);
        await _restoreSignedIn(response.result as ParseUser);
        return null;
      }
      return _message(response.error);
    } catch (error) {
      debugPrint('EVOLVE: sign in failed: $error');
      return _offline;
    }
  }

  /// Returns null on success, otherwise a message to show the user.
  Future<String?> register({
    required String name,
    required String email,
    required String password,
  }) async {
    if (!_ready) return _notReady;
    try {
      final cleanEmail = email.trim().toLowerCase();
      final user = ParseUser.createUser(cleanEmail, password, cleanEmail)
        ..set<String>('displayName', name.trim());

      final response = await user.signUp();

      if (!response.success) return _message(response.error);

      // If "Verify user emails" is switched on in Back4App, no session is
      // issued until the address is confirmed.
      if (user.sessionToken == null) {
        return 'Account created. Verify your email, then sign in.';
      }

      await _setGuest(false);
      await _restoreSignedIn(user);
      return null;
    } catch (error) {
      debugPrint('EVOLVE: registration failed: $error');
      return _offline;
    }
  }

  /// Sends a password-reset email. Never reveals whether the address exists.
  Future<String?> sendReset(String email) async {
    if (!_ready) return _notReady;
    try {
      final response = await ParseUser(null, null, email.trim().toLowerCase())
          .requestPasswordReset();

      if (response.success || response.error?.code == 205) return null;
      return _message(response.error);
    } catch (error) {
      debugPrint('EVOLVE: password reset failed: $error');
      return _offline;
    }
  }

  Future<void> signOut() async {
    final cloudSync = ref.read(cloudSyncProvider.notifier);
    final cloudSaved = await cloudSync.saveToCloud(force: true);
    state = const AuthState(AuthStatus.loading);
    await cloudSync.endUserSession(clearLocalCache: cloudSaved);

    try {
      if (_ready) {
        final dynamic current = await ParseUser.currentUser();
        if (current is ParseUser) await current.logout();
      }
    } catch (error) {
      debugPrint('EVOLVE: sign out failed: $error');
    }
    await _setGuest(false);

    // In-memory data belongs to the previous person, so reset it.
    // (Add `ref.invalidate(...)` here for any other per-user provider.)
    ref.invalidate(profileProvider);
    ref.invalidate(historyProvider);
    ref.invalidate(weightsProvider);
    ref.invalidate(routinesProvider);

    state = const AuthState(AuthStatus.signedOut);
  }

  Future<void> continueAsGuest() async {
    await _setGuest(true);
    state = const AuthState(AuthStatus.guest);
  }

  // ---------------- Helpers ----------------

  Future<void> _setGuest(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_guestKey, value);
    } catch (error) {
      debugPrint('EVOLVE: could not store guest flag: $error');
    }
  }

  String _message(ParseError? error) {
    switch (error?.code) {
      case 101:
        return 'Incorrect email or password.';
      case 202:
      case 203:
        return 'An account with this email already exists. Try signing in.';
      case 125:
        return 'That email address does not look right.';
      case 205:
        return 'Please verify your email address first.';
      case 100:
      case -1:
        return _offline;
      case 1:
        return 'The server had a problem. Please try again shortly.';
      default:
        final text = error?.message;
        return (text == null || text.isEmpty)
            ? 'Something went wrong. Please try again.'
            : text;
    }
  }
}

final authProvider = NotifierProvider<AuthN, AuthState>(AuthN.new);
