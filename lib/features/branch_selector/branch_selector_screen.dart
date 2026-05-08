// lib/features/branch_selector/branch_selector_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/branch.dart';
import '../../core/models/business.dart';
import '../../core/providers/app_context_provider.dart';
import '../../features/auth/auth_provider.dart';
import '../../shared/widgets/app_colors.dart';

// ── Provider ──────────────────────────────────────────────────────────────────

final branchesForBusinessProvider =
    FutureProvider.family<List<Branch>, String>((ref, businessId) async {
  final client = ref.watch(supabaseClientProvider);

  final rows = await client
      .from('branches')
      .select()
      .eq('business_id', businessId)
      .eq('is_active', true)
      .order('sort_order');

  return (rows as List)
      .map((r) => Branch.fromMap(r as Map<String, dynamic>))
      .toList();
});

// ── Screen ────────────────────────────────────────────────────────────────────

class BranchSelectorScreen extends ConsumerWidget {
  const BranchSelectorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Business is passed as a route argument from BusinessSelectorScreen
    final business = ModalRoute.of(context)?.settings.arguments as Business?;

    if (business == null) {
      return const Scaffold(
        body: Center(child: Text('No business selected.')),
      );
    }

    final asyncBranches = ref.watch(branchesForBusinessProvider(business.id));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select Branch',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              business.name,
              style: const TextStyle(
                  fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
      body: asyncBranches.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:   (e, _) => Center(child: Text('Error: $e')),
        data:    (branches) {
          if (branches.isEmpty) {
            return _EmptyState(
              onRefresh: () =>
                  ref.invalidate(branchesForBusinessProvider(business.id)),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Branches',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${branches.length} branch${branches.length == 1 ? '' : 'es'} available',
                style: const TextStyle(
                    fontSize: 14, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              ...branches.map((b) => _BranchCard(
                    branch:   b,
                    business: business,
                  )),
            ],
          );
        },
      ),
    );
  }
}

// ── Branch card ───────────────────────────────────────────────────────────────

class _BranchCard extends ConsumerWidget {
  final Branch   branch;
  final Business business;
  const _BranchCard({required this.branch, required this.business});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _select(context, ref),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color:        AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border:       Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width:  44,
                height: 44,
                decoration: BoxDecoration(
                  color:        AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  branch.isMain
                      ? Icons.store_rounded
                      : Icons.location_on_outlined,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          branch.name,
                          style: const TextStyle(
                            fontSize:   15,
                            fontWeight: FontWeight.w700,
                            color:      AppColors.textPrimary,
                          ),
                        ),
                        if (branch.isMain) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color:        AppColors.primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'Main',
                              style: TextStyle(
                                fontSize:   10,
                                fontWeight: FontWeight.w600,
                                color:      AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (branch.address != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        branch.address!,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _select(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(appContextProvider.notifier);

  // Show loading
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );

  try {
    // ✅ GET CONFIG FIRST
    final config = await ref
        .read(branchConfigProvider(branch.id).future);

    // ✅ CALL CORRECT METHOD (NO business param)
    await notifier.selectBranch(
      branch,
      config,
    );

    if (context.mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/pos', (_) => false);
    }
  } catch (e) {
    if (context.mounted) {
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to select branch: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}
}


final branchConfigProvider =
    FutureProvider.family<EffectiveBranchConfig, String>((ref, branchId) async {
  final client = ref.watch(supabaseClientProvider);

  final row = await client
      .from('branch_configs')
      .select()
      .eq('branch_id', branchId)
      .maybeSingle();

  if (row == null) {
    throw Exception('No config found for branch');
  }

  return EffectiveBranchConfig.fromMap(row);
});
// ── Empty state ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final VoidCallback onRefresh;
  const _EmptyState({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_off_outlined,
                size: 56, color: AppColors.textSecondary),
            const SizedBox(height: 16),
            const Text(
              'No branches found',
              style: TextStyle(
                fontSize:   18,
                fontWeight: FontWeight.w700,
                color:      AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'This business has no active branches.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: onRefresh,
              icon:  const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}