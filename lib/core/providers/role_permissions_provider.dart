// lib/core/providers/role_permissions_provider.dart
//
// Changes from old version:
//   • Replaced profile.businessId with appContextProvider — the active branch
//     config already contains role_permissions, so we read from there first.
//   • Supabase fallback now uses activeBusiness.id from AppContext.
//   • businessTypeProvider replaced with activeConfig.isRestaurant (via AppContext).
//   • toggle() saves to the branch config row, not business_configs.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/staff.dart';
import '../providers/app_context_provider.dart';
import '../providers/staff_provider.dart';
import '../../features/auth/auth_provider.dart';

// ── Tab constants (unchanged) ─────────────────────────────────────────────────

const kAllTabs = [
  'pos', 'orders', 'kitchen', 'inventory', 'utang', 'reports', 'settings'
];
const kRestaurantTabs = [
  'pos', 'orders', 'kitchen', 'inventory', 'utang', 'reports', 'settings'
];
const kRetailTabs = [
  'pos', 'orders', 'inventory', 'utang', 'reports', 'settings'
];

List<String> tabsForBusinessType(bool isRestaurant) =>
    isRestaurant ? kRestaurantTabs : kRetailTabs;

const kDefaultPermissions = <String, List<String>>{
  'manager': ['pos', 'orders', 'kitchen', 'inventory', 'utang', 'reports'],
  'cashier': ['pos', 'orders', 'utang'],
  'kitchen': ['kitchen'],
};
const kDefaultPermissionsRetail = <String, List<String>>{
  'cashier': ['pos', 'orders', 'utang'],
};

// ── State ─────────────────────────────────────────────────────────────────────

typedef RolePermMap = Map<String, Set<String>>;

class RolePermissionsNotifier extends AsyncNotifier<RolePermMap> {
  @override
  Future<RolePermMap> build() async {
    // Wait for active context — if null, return defaults
    final ctx = ref.watch(appContextProvider);
    if (ctx == null) return _defaults(isRestaurant: false);

    final isRestaurant = ctx.isRestaurant;
    final validTabs    = tabsForBusinessType(isRestaurant).toSet();

    // The EffectiveBranchConfig already carries role_permissions resolved from
    // the DB view (branch overrides merged with business defaults).
    // Use that first — it's already in memory, no extra network call needed.
    final configPerms = ctx.activeConfig.rolePermissions;
    if (configPerms.isNotEmpty) {
      debugPrint('[Perms] loaded from activeConfig: $configPerms');
      return configPerms.map((role, tabs) => MapEntry(
            role,
            Set<String>.from(tabs as List).intersection(validTabs),
          ));
    }

    // Fallback: fetch from Supabase if the config row had no permissions set
    final client = ref.watch(supabaseClientProvider);
    try {
      final row = await client
          .from('business_configs')
          .select('role_permissions')
          .eq('business_id', ctx.businessId)
          .maybeSingle();

      final raw = row?['role_permissions'] as Map<String, dynamic>?;
      if (raw == null) return _defaults(isRestaurant: isRestaurant);

      final result = raw.map((role, tabs) => MapEntry(
            role,
            Set<String>.from(tabs as List).intersection(validTabs),
          ));

      debugPrint('[Perms] loaded from Supabase fallback: $result');
      return result;
    } catch (e) {
      debugPrint('[RolePermissions] load failed: $e');
      return _defaults(isRestaurant: isRestaurant);
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(await build());
  }

  RolePermMap _defaults({required bool isRestaurant}) {
    final source =
        isRestaurant ? kDefaultPermissions : kDefaultPermissionsRetail;
    return source.map((role, tabs) => MapEntry(role, Set<String>.from(tabs)));
  }

  Future<void> toggle(String role, String tab) async {
    final current = state.value ?? _defaults(isRestaurant: false);
    final updated = Map<String, Set<String>>.from(
      current.map((r, tabs) => MapEntry(r, Set<String>.from(tabs))),
    );

    final roleTabs = updated[role] ?? {};
    roleTabs.contains(tab) ? roleTabs.remove(tab) : roleTabs.add(tab);
    updated[role] = roleTabs;
    state = AsyncData(updated);

    final ctx = ref.read(appContextProvider);
    if (ctx == null) return;

    final client = ref.read(supabaseClientProvider);
    try {
      // Save back to branch_configs so the override is branch-specific
      await client.from('branch_configs').update({
        'role_permissions':
            updated.map((r, tabs) => MapEntry(r, tabs.toList())),
      }).eq('branch_id', ctx.branchId);
    } catch (e) {
      debugPrint('[RolePermissions] save failed: $e');
    }
  }

  bool hasTab(String role, String tab) {
    if (role == 'owner') return true;
    final perms = state.value ?? _defaults(isRestaurant: false);
    return perms[role]?.contains(tab) ?? false;
  }
}

final rolePermissionsProvider =
    AsyncNotifierProvider<RolePermissionsNotifier, RolePermMap>(
        RolePermissionsNotifier.new);

// ── Active staff tabs ─────────────────────────────────────────────────────────

final activeStaffTabsProvider = Provider<Set<String>>((ref) {
  final staff = ref.watch(activeStaffProvider);
  debugPrint('[Tabs] activeStaff: ${staff?.name} role: ${staff?.role.value}');
  if (staff == null) return {};
  if (staff.role == StaffRole.owner) return kAllTabs.toSet();

  final permsAsync = ref.watch(rolePermissionsProvider);
  if (permsAsync.isLoading) return {};

  final perms = permsAsync.value ??
      kDefaultPermissions.map((r, tabs) => MapEntry(r, Set<String>.from(tabs)));

  final tabs = perms[staff.role.value] ?? {};
  debugPrint('[Tabs] tabs for ${staff.role.value}: $tabs');
  return tabs;
});