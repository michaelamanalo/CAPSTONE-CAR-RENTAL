import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/data/customer_data_source.dart';
import '../../../core/widgets/data_source_unavailable.dart';

import '../../../core/references/local_reference_scope.dart';
import '../../../core/references/reference_label.dart';

import '../../profile/presentation/customer_entry_gate.dart';
import '../../profile/customer_profile_controller.dart';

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
import '../../notifications/data/preferences_notification_repository.dart';
import '../../notifications/presentation/notification_repository_scope.dart';
import '../../notifications/presentation/notification_controller.dart';
import '../../notifications/presentation/notification_center_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.demoSession, this.locationService});

  final DemoCustomerSession? demoSession;

  /// One visit-owned service shared by SOS and navigation; injectable for tests.
  final PhoneLocationService? locationService;

  @override
  Widget build(BuildContext context) => CustomerEntryGate(
    demoSession: demoSession,
    builder: (context) => _HomeContent(
      key: ValueKey(widgetOwner(context)),
      demoSession:
          CustomerAuthScope.maybeOf(context)?.identity?.isBackend == true
          ? null
          : demoSession,
      locationService: locationService,
    ),
  );

  Object? widgetOwner(BuildContext context) =>
      demoSession ??
      (
        CustomerProfileScope.maybeOf(context)?.owner?.userId,
        CustomerProfileScope.maybeOf(context)?.owner?.isBackend,
      );
}

class _HomeContent extends StatefulWidget {
  const _HomeContent({super.key, this.demoSession, this.locationService});
  final DemoCustomerSession? demoSession;
  final PhoneLocationService? locationService;
  @override
  State<_HomeContent> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<_HomeContent> with WidgetsBindingObserver {
  int _selectedTab = 0;
  int _previousMainTab = 0;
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
  Timer? _reminderTimer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setReminderTimer(
      WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    );
  }

  void _setReminderTimer(bool foreground) {
    _reminderTimer?.cancel();
    if (foreground) {
      _reminderTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!_leavingHome) _bookings?.refresh().catchError((Object _) {});
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _setReminderTimer(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed) {
      _bookings?.refresh().catchError((Object _) {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _auth = CustomerAuthScope.maybeOf(context);
    if (_bookings == null) {
      _bookings = BookingScope.read(context);
      _bookingVisitId = _bookings!.startVisit(
        sourceMode: customerDataSource(
          backendIdentity:
              _auth?.identity?.isBackend == true ||
              CustomerProfileScope.maybeOf(context)?.owner?.isBackend == true,
          demo: widget.demoSession != null,
        ),
        customerId: widget.demoSession != null
            ? null
            : CustomerProfileScope.maybeOf(context)?.owner?.userId,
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
        repository: LocalEmergencyRepository(
          references: LocalReferenceScope.maybeOf(context),
        ),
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
      final notificationOwner = widget.demoSession != null
          ? _customerSession.displayReference
          : CustomerProfileScope.maybeOf(context)?.owner?.userId ??
                _customerSession.displayReference;
      _notifications = NotificationController(
        repository: widget.demoSession != null
            ? LocalNotificationRepository()
            : NotificationRepositoryScope.maybeOf(context) ??
                  PreferencesNotificationRepository(),
        ownerId: notificationOwner,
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
      _bookings!.refresh().catchError((Object _) {});
    }
  }

  void _syncMessageFixtures() {
    _messaging?.applyDevelopment(_development!);
    _emergency?.applyDevelopment(_development!);
    _navigation?.applyDevelopment(_development!);
    _notifications?.applyDevelopment(_development!);
    _syncLocalNotifications();
  }

  void _syncLocalNotifications() {
    final c = _notifications;
    if (c == null || !c.available) return;
    c.syncBookings(_bookings!.bookings, _bookings!.clock());
    for (final request in _emergency!.requests.where(
      (r) => !r.seeded && r.state == LocalEmergencyState.savedLocally,
    )) {
      c.recordLocal(
        id: 'emergency-${request.id}-${request.localReferenceKey ?? 'legacy'}',
        category: NotificationCategory.emergency,
        title: 'Assistance example saved locally',
        body:
            '${request.referenceId ?? 'A local assistance example'} is stored on this visit. No staff or emergency services were contacted.',
        reference: NotificationReference(
          NotificationDestination.emergency,
          request.id,
          instanceKey: request.localReferenceKey,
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
              _emergency!.requests.any(
                (r) =>
                    r.id == ref.recordId &&
                    r.localReferenceKey == ref.instanceKey,
              ),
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
            (r) =>
                r.id == n.reference!.recordId &&
                r.localReferenceKey == n.reference!.instanceKey,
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
                  ReferenceLabel(
                    label: 'SOS reference',
                    value: request.referenceId,
                    local: true,
                    copyLabel: 'Copy SOS reference',
                  ),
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

  bool get _canOpenSecondary =>
      mounted && !_leavingHome && ModalRoute.of(context)?.isCurrent == true;

  void _selectMainTab(int index) {
    if (!_canOpenSecondary) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (index == 3) {
      _openNavigation();
    } else if (index == 4) {
      _openEmergency();
    } else {
      setState(() {
        _selectedTab = index;
        _previousMainTab = index;
      });
    }
  }

  void _toggleProfile() {
    if (!_canOpenSecondary) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (_selectedTab == 3) {
        _selectedTab = _previousMainTab;
      } else {
        _previousMainTab = _selectedTab;
        _selectedTab = 3;
      }
    });
  }

  Future<void> _openNotifications() async {
    if (_openingNotifications || !_canOpenSecondary) return;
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
    if (_openingNavigation || !_canOpenSecondary) return;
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
    if (_openingEmergency || !_canOpenSecondary) return;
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
    if (mounted && confirmed == true) _selectMainTab(1);
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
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
    final textScaler = MediaQuery.textScalerOf(context);
    final labelScale = textScaler.scale(12) / 12;
    final navTheme = Theme.of(context).navigationBarTheme;
    final labelTextStyle =
        navTheme.labelTextStyle ??
        AppTheme.light.navigationBarTheme.labelTextStyle!;
    // Material caps labels at1.3x; preserve the requested scale instead.
    final scaledLabelStyle = WidgetStateProperty.resolveWith<TextStyle?>(
      (states) => labelTextStyle
          .resolve(states)!
          .copyWith(
            fontSize: labelScale == 0
                ? 12
                : 12 * labelScale / labelScale.clamp(0, 1.3),
          ),
    );
    var maxLabelHeight = 0.0;
    final labelHeights = <String, double>{};
    for (final label in ['Home', 'Bookings', 'Messages', 'Map', 'SOS']) {
      final painter =
          TextPainter(
            text: TextSpan(
              text: label,
              style: Theme.of(context).textTheme.bodyMedium!
                  .merge(labelTextStyle.resolve({WidgetState.selected})),
            ),
            textScaler: textScaler,
            textDirection: Directionality.of(context),
          )..layout(
            maxWidth:
                (MediaQuery.sizeOf(context).width -
                        MediaQuery.paddingOf(context).horizontal) /
                    5 -
                (label == 'Bookings' || label == 'Messages' ? 4 : 0),
          );
      // Icon/indicator32 + label padding4 + vertical breathing room16.
      labelHeights[label] = painter.height;
      maxLabelHeight = painter.height.clamp(maxLabelHeight, double.infinity);
      painter.dispose();
    }
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Profile',
          onPressed: _toggleProfile,
          icon: Icon(_selectedTab == 3 ? Icons.person : Icons.person_outline),
        ),
        centerTitle: true,
        toolbarHeight: customer == null
            ? (MediaQuery.textScalerOf(context).scale(24) + 16).clamp(
                56,
                double.infinity,
              )
            : (MediaQuery.textScalerOf(context).scale(36) + 20).clamp(
                64,
                double.infinity,
              ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('G-FLEET', textScaler: textScaler),
            if (customer != null)
              Text(
                'DEMO',
                textScaler: textScaler,
                style: Theme.of(context).textTheme.labelSmall,
              ),
          ],
        ),
        actions: [
          ListenableBuilder(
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
        ],
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _selectedTab,
          children: [
            _bookings!.localOperationsAvailable
                ? VehicleDashboard(onVehicleSelected: _openVehicle)
                : const DataSourceUnavailable(
                    title: 'Vehicle service unavailable',
                    message:
                        'Vehicle catalogue is not connected for this account.',
                  ),
            MyBookingsScreen(
              navigation: _navigation,
              emergency: _emergency,
              isDemo: customer != null,
              onBrowseVehicles: () => _selectMainTab(0),
            ),
            MessagesScreen(controller: _messaging!, onOpenChat: _openChat),
            CustomerProfileScreen(
              demoSession: widget.demoSession,
              session: _customerSession,
              development: _development,
              messaging: _messaging,
              emergency: _emergency,
              onViewBookings: () {
                _selectMainTab(1);
              },
              onExitDemo: _exitDemo,
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: navTheme.copyWith(
          labelTextStyle: scaledLabelStyle,
          labelPadding: const EdgeInsets.only(top: 4),
        ),
        child: NavigationBar(
          height: (maxLabelHeight + 52).clamp(80, double.infinity),
          selectedIndex: _selectedTab == 3 ? _previousMainTab : _selectedTab,
          onDestinationSelected: _selectMainTab,
          destinations: [
            for (final destination in const [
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
                icon: Icon(Icons.map_outlined),
                tooltip: 'Navigation',
                label: 'Map',
              ),
              NavigationDestination(
                icon: Icon(Icons.sos),
                tooltip: 'Emergency assistance',
                label: 'SOS',
              ),
            ])
              NavigationBarTheme(
                data: navTheme.copyWith(
                  labelPadding: EdgeInsets.only(
                    left:
                        destination.label == 'Bookings' ||
                            destination.label == 'Messages'
                        ? 2
                        : 0,
                    right:
                        destination.label == 'Bookings' ||
                            destination.label == 'Messages'
                        ? 2
                        : 0,
                    top: 4,
                    bottom: maxLabelHeight - labelHeights[destination.label]!,
                  ),
                  labelTextStyle: scaledLabelStyle,
                ),
                child: destination,
              ),
          ],
        ),
      ),
    );
  }
}
