import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/location/phone_location_service.dart';
import '../../../core/location/geolocator_phone_location_service.dart';
import '../../navigation/presentation/navigation_controller.dart';
import '../../navigation/presentation/navigation_screen.dart';
import '../../emergency/data/emergency_repository.dart';
import '../../emergency/presentation/emergency_controller.dart';
import '../../emergency/presentation/emergency_screen.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/development/development_seed_controller.dart';
import '../../auth/customer_auth_controller.dart';
import '../../auth/customer_auth_scope.dart';
import '../../../app/router/app_router.dart';
import '../../auth/customer_session.dart';
import '../../auth/demo/demo_customer_session.dart';
import '../data/sample_vehicles.dart';
import 'widgets/vehicle_dashboard.dart';
import '../../bookings/data/booking_store.dart';
import '../../bookings/presentation/booking_scope.dart';
import '../../bookings/presentation/my_bookings_screen.dart';
import '../../profile/presentation/customer_profile_screen.dart';
import '../../messages/data/messaging_repository.dart';
import '../../messages/presentation/messaging_controller.dart';
import '../../messages/presentation/messages_screen.dart';
import '../../messages/presentation/chat_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.demoSession, this.locationService});

  final DemoCustomerSession? demoSession;

  /// One visit-owned service shared by SOS and navigation; injectable for tests.
  final PhoneLocationService? locationService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedTab = 0;
  BookingStore? _bookings;
  int? _bookingVisitId;
  bool _leavingHome = false;
  DevelopmentSeedController? _development;
  CustomerAuthController? _auth;
  MessagingController? _messaging;
  EmergencyController? _emergency;
  NavigationController? _navigation;
  bool _openingNavigation = false;
  bool _openingEmergency = false;
  bool _openingChat = false;

  late final CustomerSession _customerSession;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _auth = CustomerAuthScope.maybeOf(context);
    if (_bookings == null) {
      _bookings = BookingScope.read(context);
      _bookingVisitId = _bookings!.startVisit(
        developmentAllowed: () =>
            kDebugMode && !_leavingHome && _auth?.identity?.isBackend != true,
      );
      _customerSession = LocalPreviewSession(_bookingVisitId!);
      _development = DevelopmentSeedController(
        bookings: _bookings!,
        visitId: _bookingVisitId!,
        referenceTime: DateTime.now(),
        canSeed: () => !_leavingHome && _auth?.identity?.isBackend != true,
      );
      _messaging = MessagingController(
        repository: LocalMessagingRepository(),
        canUseLocal: () =>
            !_leavingHome &&
            _bookings!.isActiveVisit(_bookingVisitId!) &&
            _auth?.identity?.isBackend != true,
      );
      _emergency = EmergencyController(
        repository: LocalEmergencyRepository(),
        locationService:
            widget.locationService ?? GeolocatorPhoneLocationService(),
        customerReference:
            _auth?.identity?.userId ?? _customerSession.displayReference,
        isOwnerActive: () =>
            !_leavingHome && _bookings!.isActiveVisit(_bookingVisitId!),
        canUseLocal: () => _auth?.identity?.isBackend != true,
        bookingExists: (id) => _bookings!.findById(id) != null,
      );
      _navigation = NavigationController(
        locationService: _emergency!.locationService,
        isOwnerActive: () => _emergency!.active,
        canUseDevelopment: () => _emergency!.available,
      );
      _development!.addListener(_syncMessageFixtures);
      _messaging!.load();
    }
  }

  void _syncMessageFixtures() {
    _messaging?.applyDevelopment(_development!);
    _emergency?.applyDevelopment(_development!);
    _navigation?.applyDevelopment(_development!);
  }

  Future<void> _openNavigation() async {
    if (_openingNavigation || _leavingHome) return;
    _openingNavigation = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).pushNamed(
        AppRouter.navigation,
        arguments: NavigationRouteArguments(
          _navigation!,
          _emergency!,
          isDemo: kDebugMode && widget.demoSession?.customer != null,
        ),
      );
    } finally {
      _openingNavigation = false;
    }
  }

  Future<void> _openEmergency() async {
    if (_openingEmergency || _leavingHome) return;
    _openingEmergency = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).pushNamed(
        AppRouter.emergency,
        arguments: EmergencyRouteArguments(
          _emergency!,
          isDemo: kDebugMode && widget.demoSession?.customer != null,
        ),
      );
    } finally {
      _openingEmergency = false;
    }
  }

  Future<void> _openChat() async {
    if (_openingChat || _leavingHome) return;
    _openingChat = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).pushNamed(
        AppRouter.chat,
        arguments: ChatRouteArguments(
          _messaging!,
          isDemo: kDebugMode && widget.demoSession?.customer != null,
        ),
      );
    } finally {
      _openingChat = false;
    }
  }

  Future<void> _openVehicle(SampleVehicle vehicle) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final confirmed = await Navigator.of(context).pushNamed(
      AppRouter.vehicleDetails,
      arguments: (
        vehicle: vehicle,
        isDemo: kDebugMode && widget.demoSession?.customer != null,
      ),
    );
    if (mounted && confirmed == true) setState(() => _selectedTab = 1);
  }

  @override
  void dispose() {
    // Also clear when the route is removed or the whole app is unmounted.
    widget.demoSession?.clear();
    _development?.removeListener(_syncMessageFixtures);
    _development?.dispose();
    _messaging?.dispose();
    _navigation?.dispose();
    _emergency?.dispose();
    // Consumers are being removed; do not notify widgets during tree disposal.
    _bookings?.endVisit(visitId: _bookingVisitId, notify: false);
    super.dispose();
  }

  void _exitDemo() {
    if (_leavingHome) return;
    _leavingHome = true;
    _bookings?.endVisit(visitId: _bookingVisitId);
    widget.demoSession?.clear();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final customer = kDebugMode ? widget.demoSession?.customer : null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('G-FLEET'),
        actions: [
          IconButton(
            tooltip: 'Navigation',
            onPressed: _openNavigation,
            icon: const Icon(Icons.map_outlined),
          ),
          IconButton(
            tooltip: 'Emergency assistance',
            onPressed: _openEmergency,
            icon: const Icon(Icons.sos),
          ),
          if (customer != null)
            const Padding(
              padding: EdgeInsets.only(right: AppTheme.fieldSpacing),
              child: Chip(
                label: Text('DEMO'),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedTab,
          children: [
            VehicleDashboard(onVehicleSelected: _openVehicle),
            MyBookingsScreen(
              navigation: _navigation,
              emergency: _emergency,
              isDemo: customer != null,
              onBrowseVehicles: () => setState(() => _selectedTab = 0),
            ),
            MessagesScreen(controller: _messaging!, onOpenChat: _openChat),
            CustomerProfileScreen(
              demoSession: widget.demoSession,
              session: _customerSession,
              development: _development,
              messaging: _messaging,
              emergency: _emergency,
              onViewBookings: () {
                if (mounted && !_leavingHome) setState(() => _selectedTab = 1);
              },
              onExitDemo: _exitDemo,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) {
          FocusScope.of(context).unfocus();
          setState(() => _selectedTab = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Bookings',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            label: 'Messages',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
