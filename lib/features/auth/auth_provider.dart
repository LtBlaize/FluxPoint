// lib/features/auth/auth_provider.dart

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/models/profile.dart';
import '../../core/models/business.dart';

// ── Registration guard ────────────────────────────────────────────────────────
// Set BEFORE signUp(), cleared after completeRegistration().
// Prevents the auth listener from navigating during the 2-step registration flow.

class RegistrationGuard {
  static bool isRegistering = false;
}

// ── Pending user ID (used by main.dart to detect mid-registration state) ──────

final pendingUserIdProvider = StateProvider<String?>((ref) => null);

// ── Core providers ────────────────────────────────────────────────────────────

final supabaseClientProvider = Provider<SupabaseClient>(
  (_) => Supabase.instance.client,
);

// Filtered auth stream — only reacts to meaningful transitions.
// Filters out tokenRefreshed, userUpdated, passwordRecovery etc.
// Deduplicates by user ID to prevent profileProvider rebuilding on
// rapid back-to-back events for the same user.
final authStateProvider = StreamProvider<User?>((ref) {
  final client = ref.watch(supabaseClientProvider);

  return client.auth.onAuthStateChange
      .where((event) =>
          event.event == AuthChangeEvent.signedIn      ||
          event.event == AuthChangeEvent.signedOut     ||
          event.event == AuthChangeEvent.initialSession ||
          event.event == AuthChangeEvent.userDeleted)
      .map((event) => event.session?.user)
      .distinct((a, b) => a?.id == b?.id);
});

// Profile — fetches with user_businesses join so Profile.businesses works.
final profileProvider = FutureProvider<Profile?>((ref) async {
  final userAsync = ref.watch(authStateProvider);
  final user = userAsync.asData?.value;
  if (user == null) return null;

  final client = ref.watch(supabaseClientProvider);
  final map = await client
      .from('profiles')
      .select('*, user_businesses(*, businesses(*))')
      .eq('id', user.id)
      .maybeSingle();

  return map != null ? Profile.fromMap(map) : null;
});

// ── Legacy convenience providers ──────────────────────────────────────────────
// Kept for backward compat — new code should read from appContextProvider.
// Will be removed once all call sites are migrated.
// These hold temporary state during the two-step registration flow.
// Cleared in business_type_screen.dart after completeRegistration() succeeds.

final pendingOwnerPinProvider = StateProvider<String?>((ref) => null);


final businessTypeProvider = Provider<BusinessType?>((ref) {
  final businesses = ref.watch(profileProvider).asData?.value?.businesses;
  return businesses?.isNotEmpty == true ? businesses!.first.businessType : null;
});

final businessProvider = Provider<Business?>((ref) {
  final businesses = ref.watch(profileProvider).asData?.value?.businesses;
  return businesses?.isNotEmpty == true ? businesses!.first : null;
});

// ── Auth service ──────────────────────────────────────────────────────────────

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(supabaseClientProvider));
});

class AuthService {
  final SupabaseClient _client;
  AuthService(this._client);

  // ── PIN hashing ─────────────────────────────────────────────────────────────

  String hashPin(String pin) {
    final bytes = utf8.encode(pin.trim());
    return sha256.convert(bytes).toString();
  }

  bool verifyPin(String inputPin, String storedHash) {
    return hashPin(inputPin) == storedHash;
  }

  // ── Login ───────────────────────────────────────────────────────────────────
  // Only authenticates — navigation is handled by authStateProvider listener
  // in main.dart.


  Future<void> login({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  // ── Registration step 1: create Supabase auth user ─────────────────────────

  Future<String> startRegistration({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
    );

    final userId = response.user?.id;
    if (userId == null) throw Exception('Registration failed.');

    int attempts = 0;
    while (_client.auth.currentSession == null && attempts < 10) {
      await Future.delayed(const Duration(milliseconds: 200));
      attempts++;
    }

    if (_client.auth.currentSession == null) {
      throw Exception('Could not establish session. Please try again.');
    }

    debugPrint('[Auth] Session confirmed: ${_client.auth.currentSession!.user.id}');
    return userId;
  }

  // ── Registration step 2: insert DB records ──────────────────────────────────

  Future<void> completeRegistration({
    required String userId,
    required String fullName,
    required String businessName,
    required String businessType,
    String ownerPin = '0000',
  }) async {
    try {
      debugPrint('=== completeRegistration START ===');

      if (_client.auth.currentSession == null) {
        int attempts = 0;
        while (_client.auth.currentSession == null && attempts < 10) {
          await Future.delayed(const Duration(milliseconds: 200));
          attempts++;
        }
        if (_client.auth.currentSession == null) {
          throw Exception('No active session. Please try again.');
        }
      }

      debugPrint('[Auth] Calling create_business_for_user RPC...');
      final result = await _client.rpc('create_business_for_user', params: {
        'p_user_id':       userId,
        'p_business_name': businessName,
        'p_business_type': businessType,
        'p_full_name':     fullName,
        'p_pin_hash':      hashPin(ownerPin),
      });

      debugPrint('[Auth] RPC result: $result');
      debugPrint('=== completeRegistration DONE ===');
    } catch (e, stack) {
      debugPrint('=== completeRegistration FAILED ===');
      debugPrint('Error: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  // ── Logout ──────────────────────────────────────────────────────────────────
  // Only signs out — navigation to /login handled by authStateProvider listener.

  Future<void> logout() async {
    await _client.auth.signOut();
  }
  Future<void> signOut() async {
  await Supabase.instance.client.auth.signOut();
}

  User? get currentUser => _client.auth.currentUser;
}