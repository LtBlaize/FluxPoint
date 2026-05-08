// lib/core/services/feature_manager.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/branch.dart'; // EffectiveBranchConfig
import '../providers/app_context_provider.dart';

// ── Provider ──────────────────────────────────────────────────────────────────

final featureManagerProvider = Provider<FeatureManager?>((ref) {
  final config = ref.watch(appContextProvider)?.activeConfig;
  return config != null ? FeatureManager.fromConfig(config) : null;
});

// ── FeatureManager ────────────────────────────────────────────────────────────

class FeatureManager {
  final List<String> features;

  FeatureManager(this.features);

  /// Build from the resolved branch config.
  factory FeatureManager.fromConfig(EffectiveBranchConfig config) {
    return FeatureManager([
      'pos',
      'orders',
      'settings',
      'reports',
      if (config.enableKitchenDisplay)  'kitchen',
      if (config.enableTableManagement) 'tables',
      if (config.enableBarcodeScanner)  'inventory',
      'credits',
    ]);
  }

  bool hasFeature(String feature) => features.contains(feature);
}