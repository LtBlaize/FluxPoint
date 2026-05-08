// lib/main.dart
//
// Changes from the old version:
//   • After login, routes to /business-select instead of /pos directly
//   • On re-launch with a saved session AND a saved branchId in prefs,
//     tries to restore context silently and go straight to /pos
//   • On logout, calls appContextProvider.notifier.clearContext()
//   • Removed profile?.business?.id SharedPreferences write from here
//     (now handled by AppContextNotifier.selectBranch)

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'config/app_router.dart';
import 'core/providers/app_context_provider.dart';
import 'core/providers/lan_orders_notifier.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/lan_client_service.dart';
import 'core/services/lan_server_service.dart';
import 'core/services/local_db_service.dart';
import 'core/services/sync_queue_service.dart';
import 'features/auth/auth_provider.dart';

// ── Device role ───────────────────────────────────────────────────────────────

final deviceRoleProvider = StateProvider<DeviceRole>((ref) => DeviceRole.pos);

enum DeviceRole { pos, kitchen }

// ── Entry point ───────────────────────────────────────────────────────────────

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  await dotenv.load(fileName: 'assets/.env');

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
      autoRefreshToken: true,
    ),
  );

  // Only sign out on real auth errors — not on network timeouts (same as before)
  final existingSession = Supabase.instance.client.auth.currentSession;
  if (existingSession != null) {
    try {
      final user = await Supabase.instance.client.auth.getUser();
      if (user.user == null) {
        debugPrint('[Boot] Stale session — no user found, signing out');
        await Supabase.instance.client.auth.signOut();
      }
    } on AuthException catch (e) {
      debugPrint('[Boot] Auth error ($e) — signing out');
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('[Boot] Network error during session check ($e) — keeping session');
    }
  }

  final prefs     = await SharedPreferences.getInstance();
  final container = ProviderContainer();

  await container.read(localDbServiceProvider).db;

  final savedRole = prefs.getString('device_role');
  DeviceRole role = DeviceRole.pos;
  if (savedRole != null) {
    role = DeviceRole.values.byNameOrNull(savedRole) ?? DeviceRole.pos;
    container.read(deviceRoleProvider.notifier).state = role;
  }

  final isPos     = savedRole == null || role == DeviceRole.pos;
  final isKitchen = role == DeviceRole.kitchen;

  if (isPos) {
    // Use saved branchId for stale data pruning if available, fall back to businessId
    final branchId   = prefs.getString('active_branch_id') ?? '';
    final businessId = prefs.getString('active_business_id') ?? '';
    final pruneKey   = branchId.isNotEmpty ? branchId : businessId;
    if (pruneKey.isNotEmpty) {
      await container.read(localDbServiceProvider).clearStaleData(pruneKey);
    }
  }

  await container.read(connectivityServiceProvider).init();
  container.read(syncQueueServiceProvider).init();

  if (isPos) {
    await container.read(lanServerServiceProvider).start();
    if (!kIsWeb && Platform.isAndroid) await WakelockPlus.enable();
    final ip = await _getLocalIp();
    if (ip != null) {
      await prefs.setString('pos_local_ip', ip);
      debugPrint('[Boot] POS server started — local IP: $ip');
    }
  }

  if (isKitchen) {
    final cachedIp = prefs.getString('cashier_ip');
    if (cachedIp != null && cachedIp.isNotEmpty) {
      container.read(cashierIpProvider.notifier).state = cachedIp;
      final reachable =
          await container.read(connectivityServiceProvider).probeLan(cachedIp);
      if (reachable) {
        final businessId = prefs.getString('active_business_id') ?? '';
        container.read(kitchenStateProvider.notifier).connect(businessId);
        debugPrint('[Boot] Kitchen — LAN client connected to $cachedIp');
      }
    }
  }

  // ── Determine initial route ────────────────────────────────────────────────
  // • No session          → /login
  // • Session + no branch → /business-select  (let user pick)
  // • Session + branch    → /pos (BusinessProvider will restore context)
  final hasSession  = Supabase.instance.client.auth.currentSession != null;
  final savedBranch = prefs.getString('active_branch_id');
  final String initialRoute;

  if (!hasSession) {
    initialRoute = '/login';
  } else if (savedBranch != null && savedBranch.isNotEmpty) {
    // Context will be restored by BusinessProvider watching savedSelectionProvider.
    // If restoration fails (branch deleted, etc.) it redirects to /business-select.
    initialRoute = '/pos';
  } else {
    initialRoute = '/business-select';
  }

  debugPrint('[Boot] savedRole: $savedRole  initialRoute: $initialRoute');

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: MyApp(initialRoute: initialRoute),
    ),
  );
}

// ── Root app ──────────────────────────────────────────────────────────────────

class MyApp extends ConsumerStatefulWidget {
  final String initialRoute;
  const MyApp({super.key, required this.initialRoute});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  bool _initialEventSkipped = false;
  bool _isNavigating = false;

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);

    ref.listen<AsyncValue<User?>>(authStateProvider, (previous, next) async {
      if (!_initialEventSkipped) {
        _initialEventSkipped = true;
        return;
      }

      final previousUser = previous?.asData?.value;
      final currentUser  = next.asData?.value;

      if (previousUser?.id == currentUser?.id) return;
      if (_isNavigating) return;
      _isNavigating = true;

      final nav = router.navigatorKey.currentState;
      if (nav == null) {
        _isNavigating = false;
        return;
      }

      try {
        if (currentUser == null) {
          // ── Signed out ───────────────────────────────────────────────────
          await ref.read(appContextProvider.notifier).clearContext();

          final isAlreadyOnLogin = nav.canPop() == false &&
              ModalRoute.of(nav.context)?.settings.name == '/login';

          if (!isAlreadyOnLogin) {
            debugPrint('[Auth] Signed out → /login');
            nav.pushNamedAndRemoveUntil('/login', (_) => false);
          }
        } else {
          // ── Signed in ────────────────────────────────────────────────────
          debugPrint('[Auth] Signed in: ${currentUser.id}');

          final isPendingRegistration = ref.read(pendingUserIdProvider) != null;
          if (isPendingRegistration) {
            debugPrint('[Auth] Mid-registration — skipping navigation');
            return;
          }

          // Check if there's a saved branch to restore from
          final prefs      = await SharedPreferences.getInstance();
          final savedBranch = prefs.getString('active_branch_id');

          if (savedBranch != null && savedBranch.isNotEmpty) {
            // BusinessProvider will restore the full context and the router
            // will automatically get featureManager once appContextProvider
            // becomes non-null. Navigate to /pos — it will show a loading
            // spinner until context is ready (handled in POSScreen).
            debugPrint('[Auth] Signed in with saved branch → /pos (restoring context)');
            nav.pushNamedAndRemoveUntil('/pos', (_) => false);
          } else {
            // Fresh login or branch was cleared — go through selector flow
            debugPrint('[Auth] Signed in, no saved branch → /business-select');
            nav.pushNamedAndRemoveUntil('/business-select', (_) => false);
          }
        }
      } finally {
        _isNavigating = false;
      }
    });

    // ── Sync toast (unchanged) ────────────────────────────────────────────────
    ref.listen<DateTime?>(syncCompleteProvider, (prev, next) {
      if (next == null) return;
      final ctx = router.navigatorKey.currentContext;
      if (ctx == null) return;
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.cloud_done_rounded, color: Colors.white, size: 16),
              SizedBox(width: 8),
              Text('All changes synced to server'),
            ],
          ),
          backgroundColor: const Color(0xFF10B981),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    });

    return MaterialApp(
      title: 'POS System',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F3460)),
        useMaterial3: true,
        fontFamily: 'Inter',
      ),
      navigatorKey: router.navigatorKey,
      initialRoute: widget.initialRoute,
      onGenerateRoute: router.onGenerateRoute,
    );
  }
}

// ── Helpers (unchanged) ───────────────────────────────────────────────────────

Future<String?> _getLocalIp() async {
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLinkLocal: false,
    );
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
  } catch (e) {
    debugPrint('[Boot] Could not determine local IP: $e');
  }
  return null;
}

extension _EnumByNameOrNull<T extends Enum> on Iterable<T> {
  T? byNameOrNull(String name) {
    for (final v in this) {
      if (v.name == name) return v;
    }
    return null;
  }
}

Future<void> savePosIp(String ip, WidgetRef ref) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('cashier_ip', ip);
  ref.read(cashierIpProvider.notifier).state = ip;
  debugPrint('[Settings] POS IP saved: $ip');
}

Future<String?> readPosLocalIp() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString('pos_local_ip');
}