// lib/config/app_router.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/staff.dart';
import '../core/providers/app_context_provider.dart';
import '../core/providers/role_permissions_provider.dart';
import '../core/providers/staff_provider.dart';
import '../core/services/feature_manager.dart';
import '../features/auth/auth_provider.dart';
import '../features/auth/business_type_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/auth/role_selection_screen.dart';
import '../features/branch_selector/branch_selector_screen.dart';
import '../features/business_selector/business_selector_screen.dart';
import '../features/credits/credits_screen.dart';
import '../features/inventory/inventory_screen.dart';
import '../features/kitchen/kitchen_screen.dart';
import '../features/orders/orders_screen.dart';
import '../features/pos/pos_screen.dart';
import '../features/settings/settings_screen.dart';

// ── Provider ──────────────────────────────────────────────────────────────────

final appRouterProvider = Provider<AppRouter>((ref) {
  final config         = ref.watch(appContextProvider)?.activeConfig;
  final featureManager = config != null ? FeatureManager.fromConfig(config) : null;
  return AppRouter(featureManager, ref);
});

// ── Router ────────────────────────────────────────────────────────────────────

class AppRouter {
  final FeatureManager? featureManager;
  final Ref _ref;
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  AppRouter(this.featureManager, this._ref);

  static const _tabForRoute = <String, String>{
    '/pos':       'pos',
    '/orders':    'orders',
    '/kitchen':   'kitchen',
    '/tables':    'kitchen',
    '/inventory': 'inventory',
    '/credits':   'utang',
    '/reports':   'reports',
    '/settings':  'settings',
  };

  bool _canAccessTab(String tab) {
    final staff = _ref.read(activeStaffProvider);
    if (staff == null) return false;
    if (staff.role == StaffRole.owner) return true;
    final perms = _ref.read(rolePermissionsProvider).value ?? {};
    return perms[staff.role.value]?.contains(tab) ?? false;
  }

  Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final name = settings.name;

    // ── Always-accessible ─────────────────────────────────────────────────────
    if (name == '/login')           return _route(const LoginScreen());
    if (name == '/register')        return _route(const RegisterScreen());
    if (name == '/business-type')   return _route(const BusinessTypeScreen());
    if (name == '/role-select')     return _route(const RoleSelectionScreen());
    if (name == '/business-select') return _route(const BusinessSelectorScreen());

    // ── Branch select — passes Business argument through route settings ───────
    if (name == '/branch-select') {
      return MaterialPageRoute(
        builder:  (_) => const BranchSelectorScreen(),
        settings: settings,
      );
    }

    // ── No context yet ────────────────────────────────────────────────────────
    if (featureManager == null) {
      final user = _ref.read(authStateProvider).value;
      return user != null
          ? _route(const BusinessSelectorScreen())
          : _route(const LoginScreen());
    }

    final fm = featureManager!;

    // ── Feature guards ────────────────────────────────────────────────────────
    if (name == '/kitchen'   && !fm.hasFeature('kitchen'))   return _pos(fm);
    if (name == '/inventory' && !fm.hasFeature('inventory')) return _pos(fm);
    if (name == '/tables'    && !fm.hasFeature('tables'))    return _pos(fm);
    if (name == '/credits'   && !fm.hasFeature('credits'))   return _pos(fm);

    // ── Permission guards ─────────────────────────────────────────────────────
    final requiredTab = _tabForRoute[name];
    if (requiredTab != null && !_canAccessTab(requiredTab)) return _pos(fm);

    // ── Protected routes ──────────────────────────────────────────────────────
    return switch (name) {
      '/pos'       => _route(POSScreen(featureManager: fm)),
      '/orders'    => _route(OrdersScreen(featureManager: fm)),
      '/kitchen'   => _route(const KitchenScreen()),
      '/inventory' => _route(const InventoryScreen()),
      '/settings'  => _route(SettingsScreen(featureManager: fm)),
      '/credits'   => _route(CreditsScreen(featureManager: fm)),
      _            => _pos(fm),
    };
  }

  MaterialPageRoute<dynamic> _route(Widget page) =>
      MaterialPageRoute(builder: (_) => page);

  MaterialPageRoute<dynamic> _pos(FeatureManager fm) =>
      _route(POSScreen(featureManager: fm));
}