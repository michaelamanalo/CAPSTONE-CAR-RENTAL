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
import '../../bookings/presentation/booking_details_screen.dart';
import '../../emergency/domain/emergency_request.dart';
import '../../notifications/domain/customer_notification.dart';
import '../../notifications/data/notification_repository.dart';
import '../../notifications/presentation/notification_controller.dart';
import '../../notifications/presentation/notification_center_screen.dart';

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
  bool _openingNotifications = false;
  bool _openingNotificationRecord = false;
  NotificationController? _notifications;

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
      _notifications = NotificationController(
        repository: LocalNotificationRepository(),
        ownerId: _auth?.identity?.userId ?? _customerSession.displayReference,
        isOwnerActive: () =>
            !_leavingHome && _bookings!.isActiveVisit(_bookingVisitId!),
        canUseLocal: () => _auth?.identity?.isBackend != true,
      );
      _bookings!.addListener(_syncLocalNotifications);
      _emergency!.addListener(_syncLocalNotifications);
      _messaging!.addListener(_syncLocalNotifications);
      _notifications!.load();
      _development!.addListener(_syncMessageFixtures);
      _messaging!.load();
    }
  }

  void _syncMessageFixtures() {
    _messaging?.applyDevelopment(_development!);
    _emergency?.applyDevelopment(_development!);
    _navigation?.applyDevelopment(_development!);
    _notifications?.applyDevelopment(_development!);
  }

  void _syncLocalNotifications() {
    final c = _notifications;
    if (c == null || !c.available) return;
    for (final booking in _bookings!.bookings.where(
      (b) => !b.id.startsWith('DEV-'),
    )) {
      c.recordLocal(
        id: 'booking-${booking.id}',
        category: NotificationCategory.booking,
        title: 'Mock booking saved locally',
        body:
            '${booking.id} is stored for this visit only. No staff approval or real reservation.',
        reference: NotificationReference(
          NotificationDestination.booking,
          booking.id,
        ),
      );
    }
    for (final request in _emergency!.requests.where(
      (r) => !r.seeded && r.state == LocalEmergencyState.savedLocally,
    )) {
      c.recordLocal(
        id: 'emergency-${request.id}',
        category: NotificationCategory.emergency,
        title: 'Assistance example saved locally',
        body:
            '${request.id} is stored on this visit. No staff or emergency services were contacted.',
        reference: NotificationReference(
          NotificationDestination.emergency,
          request.id,
        ),
      );
    }
    for (final message in _messaging!.messages.where(
      (m) => m.seeded && m.id.startsWith('DEV-INCOMING-'),
    )) {
      c.recordLocal(
        id: 'message-${message.id}',
        category: NotificationCategory.message,
        title: 'Fictional incoming message',
        body: 'Development message example only. No real staff communication.',
        reference: NotificationReference(
          NotificationDestination.message,
          message.id,
        ),
        development: true,
      );
    }
  }

  bool _notificationRecordExists(NotificationReference ref) =>
      switch (ref.destination) {
        NotificationDestination.booking =>
          _bookings!.isActiveVisit(_bookingVisitId!) &&
              _bookings!.findById(ref.recordId) != null,
        NotificationDestination.message =>
          _messaging!.available &&
              _messaging!.messages.any((m) => m.id == ref.recordId),
        NotificationDestination.emergency =>
          _emergency!.available &&
              _emergency!.requests.any((r) => r.id == ref.recordId),
      };

  Future<bool> _openNotificationRecord(CustomerNotification n) async {
    if (_openingNotificationRecord ||
        _leavingHome ||
        !_notifications!.canOpen(n, _notificationRecordExists)) {
      return false;
    }
    _openingNotificationRecord = true;
    _notifications!.markRead(n.id);
    try {
      switch (n.reference!.destination) {
        case NotificationDestination.booking:
          await Navigator.of(context).pushNamed(
            AppRouter.bookingDetails,
            arguments: BookingDetailsRouteArguments(
              n.reference!.recordId,
              _emergency!,
              navigation: _navigation,
              isDemo: widget.demoSession?.customer != null,
            ),
          );
        case NotificationDestination.message:
          await _openChat();
        case NotificationDestination.emergency:
          final request = _emergency!.requests.firstWhere(
            (r) => r.id == n.reference!.recordId,
          );
          var closed = false;
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              scrollable: true,
              title: Text(
                request.seeded
                    ? 'Fictional assistance sample'
                    : 'Local assistance example',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Local reference: ${request.id}'),
                  Text(request.category.label),
                  if (request.description.isNotEmpty) Text(request.description),
                  Text('Local state: ${request.state.label}'),
                  if (request.fictionalAcknowledgment)
                    const Text(
                      'Fictional staff acknowledgment sample. No real staff saw this request.',
                    ),
                  const Text(localEmergencyNotice),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    if (closed ||
                        ModalRoute.of(dialogContext)?.isCurrent != true) {
                      return;
                    }
                    closed = true;
                    Navigator.of(dialogContext).pop();
                  },
                  child: const Text('Close'),
                ),
              ],
            ),
          );
      }
      return true;
    } finally {
      _openingNotificationRecord = false;
    }
  }

  Future<void> _openNotifications() async {
    if (_openingNotifications || _leavingHome) return;
    _openingNotifications = true;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: '/notifications'),
          builder: (_) => NotificationCenterScreen(
            controller: _notifications!,
            onOpen: _openNotificationRecord,
            isDemo: kDebugMode && widget.demoSession?.customer != null,
          ),
        ),
      );
    } finally {
      _openingNotifications = false;
    }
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
    if (_leavingHome || ModalRoute.of(context)?.isCurrent != true) return;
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
    _bookings?.removeListener(_syncLocalNotifications);
    _emergency?.removeListener(_syncLocalNotifications);
    _messaging?.removeListener(_syncLocalNotifications);
    _notifications?.dispose();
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
            VehicleDashboard(
              onVehicleSelected: _openVehicle,
              headerAction: ListenableBuilder(
                listenable: _notifications!,
                builder: (context, _) => IconButton(
                  tooltip: 'Notifications',
                  onPressed: _openNotifications,
                  icon: Badge(
                    isLabelVisible: _notifications!.unreadCount > 0,
                    label: Text('${_notifications!.unreadCount}'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                ),
              ),
            ),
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
