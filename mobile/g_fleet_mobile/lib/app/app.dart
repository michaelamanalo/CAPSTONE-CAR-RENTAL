import 'package:flutter/material.dart';

import 'router/app_router.dart';
import 'theme/app_theme.dart';
import '../features/bookings/data/booking_store.dart';
import '../features/bookings/presentation/booking_scope.dart';
import '../features/auth/customer_auth.dart';
import '../features/auth/customer_auth_controller.dart';
import '../features/auth/customer_auth_scope.dart';
import '../features/auth/data/supabase_customer_auth_repository.dart';

class GFleetApp extends StatefulWidget {
  const GFleetApp({super.key, this.authRepository});
  final CustomerAuthRepository? authRepository;

  @override
  State<GFleetApp> createState() => _GFleetAppState();
}

class _GFleetAppState extends State<GFleetApp> {
  final _bookings = BookingStore();
  late final CustomerAuthController _auth;
  String? _lastUserId;
  int _navigationEpoch = 0;

  @override
  void initState() {
    super.initState();
    _auth = CustomerAuthController(
      widget.authRepository ??
          const SupabaseAuthConfiguration.environment().createRepository(),
    );
    _auth.addListener(_onAuthChanged);
    _auth.start();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    final ownerId = _auth.identity?.isBackend == true
        ? _auth.identity!.userId
        : null;
    if (_lastUserId != ownerId) {
      _lastUserId = ownerId;
      _bookings.endVisit(notify: false);
      _navigationEpoch++;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _auth.dispose();
    _bookings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomerAuthScope(
      controller: _auth,
      child: BookingScope(
        store: _bookings,
        child: MaterialApp(
          key: ValueKey(_navigationEpoch),
          title: 'G-FLEET',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.system,
          initialRoute: AppRouter.landing,
          routes: AppRouter.routes,
        ),
      ),
    );
  }
}
