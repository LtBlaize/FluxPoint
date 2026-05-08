// lib/core/providers/app_context_provider.dart
//
// The single source of truth for which business + branch is active.
//
// Usage in any provider or widget:
//   final ctx = ref.watch(appContextProvider);        // AppContext? (null = not selected)
//   final ctx = ref.watch(requireAppContextProvider); // AppContext  (throws if null)
//
// Selection flow:
//   1. User logs in → BusinessSelectorScreen calls selectBusiness()
//   2. User picks a branch → BranchSelectorScreen calls selectBranch()
//   3. AppContext is now non-null → router pushes to /pos
//   4. On logout → clearContext() wipes everything

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/app_context.dart';
import '../models/branch.dart';
import '../models/business.dart';

// ── Keys persisted to SharedPreferences ──────────────────────────────────────

const _kBusinessId = 'active_business_id';
const _kBranchId   = 'active_branch_id';

// ── Provider ──────────────────────────────────────────────────────────────────

/// Nullable — null means the user hasn't selected a business+branch yet.
/// Most UI code should use [requireAppContextProvider] instead.
final appContextProvider =
    NotifierProvider<AppContextNotifier, AppContext?>(AppContextNotifier.new);

/// Throws [StateError] if called before a business+branch is selected.
/// Use this in providers that must only run inside the POS flow.
final requireAppContextProvider = Provider<AppContext>((ref) {
  final ctx = ref.watch(appContextProvider);
  if (ctx == null) {
    throw StateError(
      'requireAppContextProvider: no active business/branch selected. '
      'Ensure the selection flow completes before accessing this provider.',
    );
  }
  return ctx;
});

// ── Convenience re-exports (avoids drilling into AppContext everywhere) ────────

/// The active branchId — use this to scope all branch-level providers.
final activeBranchIdProvider = Provider<String>((ref) {
  return ref.watch(requireAppContextProvider).branchId;
});

/// The active businessId.
final activeBusinessIdProvider = Provider<String>((ref) {
  return ref.watch(requireAppContextProvider).businessId;
});

/// The resolved effective config for the active branch.
final activeConfigProvider = Provider<EffectiveBranchConfig>((ref) {
  return ref.watch(requireAppContextProvider).activeConfig;
});

// ── Notifier ──────────────────────────────────────────────────────────────────

class AppContextNotifier extends Notifier<AppContext?> {
  @override
  AppContext? build() {
    // Start null — the selection flow populates this.
    // We attempt to restore from prefs asynchronously after build.
    _tryRestoreFromPrefs();
    return null;
  }

  // ── Public API ──────────────────────────────────────────────────────────────

  /// Step 1: called by BusinessSelectorScreen when the user taps a business.
  /// Does NOT set the full context yet — branch must also be selected.
  /// Returns the selected business so the caller can proceed to branch selection.
  void selectBusiness(Business business) {
    // If switching businesses, clear any previously selected branch
    final current = state;
    if (current != null && current.businessId != business.id) {
      state = null;
    }
    // Store the pending business so branch selector can read it
    _pendingBusiness = business;
    debugPrint('[AppContext] Business selected: ${business.name} (${business.id})');
  }

  /// Step 2: called by BranchSelectorScreen with both the branch and its
  /// resolved config. After this, appContextProvider is non-null and the
  /// router can push to /pos.
  Future<void> selectBranch(
    Branch branch,
    EffectiveBranchConfig config,
  ) async {
    final business = _pendingBusiness;
    if (business == null) {
      throw StateError(
        'selectBranch called before selectBusiness. '
        'Always call selectBusiness first.',
      );
    }

    final userId = Supabase.instance.client.auth.currentUser?.id ?? '';

    state = AppContext(
      userId:         userId,
      activeBusiness: business,
      activeBranch:   branch,
      activeConfig:   config,
    );

    await _persistSelection(business.id, branch.id);
    debugPrint('[AppContext] Branch selected: ${branch.name} (${branch.id}) — context ready');
  }

  /// Call this when the user switches branch from within the app
  /// (e.g. a "switch branch" button in settings).
  /// Keeps the same business, replaces the branch.
  Future<void> switchBranch(
    Branch branch,
    EffectiveBranchConfig config,
  ) async {
    final current = state;
    if (current == null) return;

    state = current.copyWith(
      activeBranch: branch,
      activeConfig: config,
    );

    await _persistSelection(current.businessId, branch.id);
    debugPrint('[AppContext] Branch switched to: ${branch.name}');
  }

  /// Wipe active context on logout or explicit sign-out.
  Future<void> clearContext() async {
    _pendingBusiness = null;
    state = null;
    await _clearPersistedSelection();
    debugPrint('[AppContext] Context cleared');
  }

  // ── Internal ────────────────────────────────────────────────────────────────

  /// Holds the business the user tapped while they're still choosing a branch.
  Business? _pendingBusiness;

  /// Attempt to restore the last-used business+branch from SharedPreferences.
  /// This lets the app skip the selector screens on re-launch if the user
  /// already chose a branch in a previous session.
  ///
  /// The caller (main.dart or the router) must still validate that the IDs
  /// still exist in Supabase before trusting the restored context — this
  /// method only restores IDs, not full objects. Full restoration is done
  /// by [tryRestoreContext] which accepts the loaded objects.
  Future<void> _tryRestoreFromPrefs() async {
    try {
      final prefs      = await SharedPreferences.getInstance();
      final businessId = prefs.getString(_kBusinessId);
      final branchId   = prefs.getString(_kBranchId);

      if (businessId != null && branchId != null) {
        debugPrint('[AppContext] Prefs: found saved businessId=$businessId branchId=$branchId');
        // IDs are available — the business_provider + branch_provider will
        // pick these up and call tryRestoreContext() once they load.
      }
    } catch (e) {
      debugPrint('[AppContext] Prefs restore error: $e');
    }
  }

  /// Called by the BusinessProvider/BranchProvider after they load data and
  /// want to restore the full context without going through the selector screens.
  Future<void> tryRestoreContext({
    required Business business,
    required Branch branch,
    required EffectiveBranchConfig config,
  }) async {
    final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
    _pendingBusiness = business;

    state = AppContext(
      userId:         userId,
      activeBusiness: business,
      activeBranch:   branch,
      activeConfig:   config,
    );

    debugPrint('[AppContext] Context restored from prefs: '
        '${business.name} / ${branch.name}');
  }

  Future<void> _persistSelection(String businessId, String branchId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kBusinessId, businessId);
      await prefs.setString(_kBranchId,   branchId);
    } catch (e) {
      debugPrint('[AppContext] Failed to persist selection: $e');
    }
  }

  Future<void> _clearPersistedSelection() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kBusinessId);
      await prefs.remove(_kBranchId);
    } catch (e) {
      debugPrint('[AppContext] Failed to clear persisted selection: $e');
    }
  }
}

// ── Saved IDs provider (used by business + branch providers to auto-restore) ──

/// Exposes the last-persisted business+branch IDs from SharedPreferences.
/// Used by BusinessProvider and BranchProvider to auto-restore context on boot.
final savedSelectionProvider =
    FutureProvider<({String? businessId, String? branchId})>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return (
    businessId: prefs.getString(_kBusinessId),
    branchId:   prefs.getString(_kBranchId),
  );
});