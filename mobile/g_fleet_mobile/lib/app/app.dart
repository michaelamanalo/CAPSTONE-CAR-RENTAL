import 'package:flutter/material.dart';

import '../core/data/customer_data_source.dart';

import '../core/references/local_reference_registry.dart';
import '../core/references/local_reference_scope.dart';

import '../features/profile/customer_profile_controller.dart';
import '../features/profile/customer_profile_repository.dart';
import '../features/profile/supabase_customer_profile_repository.dart';

import '../core/connectivity/connectivity_controller.dart';
import '../core/connectivity/connectivity_indicator.dart';
import '../core/connectivity/connectivity_service.dart';

import 'router/app_router.dart';
import 'theme/app_theme.dart';
import '../features/bookings/data/booking_store.dart';
import '../features/bookings/data/booking_persistence.dart';
import '../features/notifications/data/preferences_notification_repository.dart';
import '../features/notifications/presentation/notification_repository_scope.dart';
import '../features/bookings/presentation/booking_scope.dart';
import '../features/auth/customer_auth.dart';
import '../features/auth/customer_auth_controller.dart';
import '../features/auth/customer_auth_scope.dart';
import '../features/auth/data/supabase_customer_auth_repository.dart';

class GFleetApp extends StatefulWidget {
  const GFleetApp({
    super.key,
    this.authRepository,
    this.connectivityService,
    this.profileRepository,
    this.bookingStore,
  });
  final CustomerAuthRepository? authRepository;
  final ConnectivityService? connectivityService;
  final CustomerProfileRepository? profileRepository;
  final BookingStore? bookingStore;

  @override
  State<GFleetApp> createState() => _GFleetAppState();
}

class _GFleetAppState extends State<GFleetApp> with WidgetsBindingObserver {
  late final BookingStore _bookings;
  late final LocalReferenceRegistry _references;
  final _localNotifications = PreferencesNotificationRepository();
  late final CustomerAuthController _auth;
  late final CustomerProfileController _profile;
  late final ConnectivityController _connectivity;
  ({String userId, bool isBackend})? _lastOwner;
  int _navigationEpoch = 0;

  @override
  void initState() {
    super.initState();
    _references = widget.bookingStore?.references ?? LocalReferenceRegistry();
    _bookings =
        widget.bookingStore ??
        BookingStore(
          persistence: PreferencesBookingPersistence(),
          references: _references,
        );
    _connectivity = ConnectivityController(
      widget.connectivityService ?? PlatformConnectivityService(),
    );
    WidgetsBinding.instance.addObserver(this);
    _connectivity.setForeground(
      WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
    final authRepository =
        widget.authRepository ??
        SupabaseAuthConfiguration.environment().createRepository();
    _auth = CustomerAuthController(authRepository);
    _profile = CustomerProfileController(
      widget.profileRepository ??
          RoutedCustomerProfileRepository(
            local: LocalCustomerProfileRepository(references: _references),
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
    if (state == AppLifecycleState.resumed) {
      _bookings.refresh().catchError((Object _) {});
    }
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final owner = _auth.identity != null
        ? (userId: _auth.identity!.userId, isBackend: _auth.identity!.isBackend)
        : null;
    final ownerChanged = _lastOwner != owner;
    if (ownerChanged) {
      _lastOwner = owner;
      _bookings.endVisit(notify: false);
      _navigationEpoch++;
    }
    // A token/status notification for the same local owner must not turn an
    // active, isolated demo visit into an ordinary local visit.
    if (ownerChanged ||
        _auth.identity?.isBackend == true ||
        _bookings.sourceMode != CustomerDataSource.developmentDemo) {
      _bookings.setSourceMode(
        customerDataSource(backendIdentity: _auth.identity?.isBackend == true),
        notify: false,
      );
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
    return LocalReferenceScope(
      registry: _references,
      child: CustomerAuthScope(
        controller: _auth,
        child: CustomerProfileScope(
          controller: _profile,
          child: BookingScope(
            store: _bookings,
            child: NotificationRepositoryScope(
              repository: _localNotifications,
              child: MaterialApp(
                key: ValueKey(_navigationEpoch),
                title: 'G-FLEET',
                debugShowCheckedModeBanner: false,
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: ThemeMode.system,
                initialRoute: AppRouter.landing,
                routes: AppRouter.routes,
                builder: (context, child) => ConnectivityIndicator(
                  controller: _connectivity,
                  child: child!,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
