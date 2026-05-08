// lib/config/app_context.dart
//
// Pure data class — no Riverpod, no Flutter imports.
// Holds the three things every provider needs at runtime:
//   • which user is logged in
//   • which business they selected
//   • which branch they selected (+ its resolved config)
//
// Consumed via AppContextProvider (app_context_provider.dart).

import '../core/models/branch.dart';
import '../core/models/business.dart';

class AppContext {
  final String userId; // Supabase auth UID
  final Business activeBusiness;
  final Branch activeBranch;
  final EffectiveBranchConfig activeConfig; // resolved branch + business settings

  const AppContext({
    required this.userId,
    required this.activeBusiness,
    required this.activeBranch,
    required this.activeConfig,
  });

  // Convenience getters used throughout the app.
  // Prefer these over drilling into activeBranch/activeBusiness directly.

  String get businessId => activeBusiness.id;
  String get branchId   => activeBranch.id;

  /// Unique key used to namespace local SQLite tables for this branch.
  /// Format: "b_{branchId}" — short, URL-safe, collision-free across businesses.
  String get dbKey => 'b_$branchId';

  /// Whether this branch is a restaurant-style business (affects UI features).
  bool get isRestaurant => activeBusiness.businessType.isRestaurant;

  AppContext copyWith({
    String?               userId,
    Business?             activeBusiness,
    Branch?               activeBranch,
    EffectiveBranchConfig? activeConfig,
  }) =>
      AppContext(
        userId:         userId         ?? this.userId,
        activeBusiness: activeBusiness ?? this.activeBusiness,
        activeBranch:   activeBranch   ?? this.activeBranch,
        activeConfig:   activeConfig   ?? this.activeConfig,
      );

  @override
  String toString() =>
      'AppContext(user: $userId, business: ${activeBusiness.name}, '
      'branch: ${activeBranch.name})';
}