import 'package:flutter/material.dart';

import '../features/profile/customer_profile_controller.dart';
import '../features/profile/customer_profile_repository.dart';
import '../features/profile/supabase_customer_profile_repository.dart';

import '../core/connectivity/connectivity_controller.dart';
import '../core/connectivity/connectivity_indicator.dart';
import '../core/connectivity/connectivity_service.dart';

import 'router/app_router.dart';
import 'theme/app_theme.dart';
import '../features/bookings/data/booking_store.dart';
import '../features/bookings/presentation/booking_scope.dart';
import '../features/auth/customer_auth.dart';
import '../features/auth/customer_auth_controller.dart';
import '../features/auth/customer_auth_scope.dart';
import '../features/auth/data/supabase_customer_auth_repository.dart';
import '../features/auth/presentation/turnstile_challenge.dart';

class GFleetApp extends StatefulWidget {
  const GFleetApp({
    super.key,
    this.authRepository,
    this.connectivityService,
    this.profileRepository,
  });
  final CustomerAuthRepository? authRepository;
  final ConnectivityService? connectivityService;
  final CustomerProfileRepository? profileRepository;

  @override
  State<GFleetApp> createState() => _GFleetAppState();
}

class _GFleetAppState extends State<GFleetApp> with WidgetsBindingObserver {
  final _bookings = BookingStore();
  GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final CustomerAuthController _auth;
  late final CustomerProfileController _profile;
  late final ConnectivityController _connectivity;
  ({String userId, bool isBackend})? _lastOwner;
  int _navigationEpoch = 0;

  @override
  void initState() {
    super.initState();
    _connectivity = ConnectivityController(
      widget.connectivityService ?? PlatformConnectivityService(),
    );
    WidgetsBinding.instance.addObserver(this);
    _connectivity.setForeground(
      WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    final authConfiguration = const SupabaseAuthConfiguration.environment();
    final authRepository =
        widget.authRepository ??
        authConfiguration.createRepository(
          captchaTokenSupplier: TurnstileTokenSupplier(
            navigatorState: () => _navigatorKey.currentState,
            siteKey: authConfiguration.turnstileSiteKey,
            baseUri:
                Uri.tryParse(authConfiguration.url) ??
                Uri(scheme: 'https', host: 'invalid.invalid'),
          ),
        );
    _auth = CustomerAuthController(authRepository);
    _profile = CustomerProfileController(
      widget.profileRepository ??
          RoutedCustomerProfileRepository(
            local: LocalCustomerProfileRepository(),
            backend: authRepository is SupabaseCustomerAuthRepository
                ? SupabaseCustomerProfileRepository(
                    client: () => authRepository.customerProfileClient,
                  )
                : null,
          ),
    );
    _profile.addListener(_onProfileChanged);
    _auth.addListener(_onAuthChanged);
    _auth.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _connectivity.setForeground(state == AppLifecycleState.resumed);
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final owner = _auth.identity != null
        ? (userId: _auth.identity!.userId, isBackend: _auth.identity!.isBackend)
        : null;
    if (_lastOwner != owner) {
      _lastOwner = owner;
      _navigatorKey = GlobalKey<NavigatorState>();
      _bookings.endVisit(notify: false);
      _navigationEpoch++;
    }
    _profile.syncAuth(_auth);
    setState(() {});
  }

  void _onProfileChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _connectivity.dispose();
    _auth.removeListener(_onAuthChanged);
    _auth.dispose();
    _profile.removeListener(_onProfileChanged);
    _profile.dispose();
    _bookings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomerAuthScope(
      controller: _auth,
      child: CustomerProfileScope(
        controller: _profile,
        child: BookingScope(
          store: _bookings,
          child: MaterialApp(
            navigatorKey: _navigatorKey,
            key: ValueKey(_navigationEpoch),
            title: 'G-FLEET',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: ThemeMode.system,
            initialRoute: AppRouter.landing,
            routes: AppRouter.routes,
            builder: (context, child) =>
                ConnectivityIndicator(controller: _connectivity, child: child!),
          ),
        ),
      ),
    );
  }
}
