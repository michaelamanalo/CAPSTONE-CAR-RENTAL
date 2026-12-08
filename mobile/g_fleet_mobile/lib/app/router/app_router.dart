import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/widgets/placeholder_page.dart';
import '../../features/auth/demo/demo_customer_session.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/profile/presentation/customer_entry_gate.dart';
import '../../features/home/data/sample_vehicles.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/home/presentation/landing_screen.dart';
import '../../features/vehicles/presentation/vehicle_details_screen.dart';
import '../../features/bookings/presentation/booking_form_screen.dart';
import '../../features/bookings/domain/booking_draft.dart';
import '../../features/bookings/presentation/booking_review_screen.dart';
import '../../features/bookings/presentation/booking_details_screen.dart';
import '../../features/bookings/presentation/payment_instructions_screen.dart';
import '../../features/bookings/presentation/booking_source_gate.dart';
import '../../features/messages/presentation/chat_screen.dart';
import '../../features/emergency/presentation/emergency_screen.dart';
import '../../features/navigation/presentation/navigation_screen.dart';

abstract final class AppRouter {
  static const landing = '/';
  static const home = '/home';
  static const login = '/login';
  static const registration = '/register';
  static const forgotPassword = '/forgot-password';
  static const vehicleDetails = '/vehicle-details';
  static const bookingForm = '/booking-form';
  static const bookingReview = '/booking-review';
  static const bookingDetails = '/booking-details';
  static const paymentInstructions = '/payment-instructions';
  static const chat = '/chat';
  static const emergency = '/emergency';
  static const navigation = '/navigation';

  static Map<String, WidgetBuilder> get routes => {
    for (final entry in _routes.entries)
      entry.key: [landing, login, forgotPassword].contains(entry.key)
          ? entry.value
          : (context) => CustomerEntryGate(
              demoSession:
                  ModalRoute.of(context)?.settings.arguments
                      is DemoCustomerSession
                  ? ModalRoute.of(context)!.settings.arguments
                        as DemoCustomerSession
                  : null,
              builder:
                  [
                    vehicleDetails,
                    bookingForm,
                    bookingReview,
                    bookingDetails,
                    paymentInstructions,
                  ].contains(entry.key)
                  ? (context) => BookingSourceGate(child: entry.value(context))
                  : entry.value,
            ),
  };

  static final Map<String, WidgetBuilder> _routes = {
    paymentInstructions: (context) {
      final args = ModalRoute.of(context)?.settings.arguments;
      return PaymentInstructionsScreen(
        bookingId: args is ({String bookingId, bool isDemo})
            ? args.bookingId
            : '',
        isDemo:
            args is ({String bookingId, bool isDemo}) &&
            kDebugMode &&
            args.isDemo,
      );
    },
    landing: (_) => const LandingScreen(),
    navigation: (context) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is! NavigationRouteArguments ||
          !args.controller.active ||
          !args.emergency.active) {
        return const PlaceholderPage(
          title: 'Navigation unavailable',
          message: 'Open navigation from Home.',
        );
      }
      return NavigationScreen(arguments: args);
    },
    emergency: (context) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is! EmergencyRouteArguments || args.controller.isDisposed) {
        return const PlaceholderPage(
          title: 'Emergency assistance unavailable',
          message:
              'Open emergency assistance from Home. No staff are contacted.',
        );
      }
      return EmergencyScreen(
        controller: args.controller,
        bookingReference: args.bookingReference,
        isDemo: kDebugMode && args.isDemo,
      );
    },
    chat: (context) {
      final arguments = ModalRoute.of(context)?.settings.arguments;
      if (arguments is! ChatRouteArguments || arguments.controller.isDisposed) {
        return const PlaceholderPage(
          title: 'Messaging service unavailable',
          message: 'Open a conversation from Messages.',
        );
      }
      return ChatScreen(
        controller: arguments.controller,
        isDemo: kDebugMode && arguments.isDemo,
      );
    },
    home: (context) {
      final arguments = ModalRoute.of(context)?.settings.arguments;
      return HomeScreen(
        demoSession: kDebugMode && arguments is DemoCustomerSession
            ? arguments
            : null,
      );
    },
    if (kDebugMode) login: (_) => const LoginScreen(developmentOnly: true),
    registration: (_) => const HomeScreen(),
    if (kDebugMode) forgotPassword: (_) => const ForgotPasswordScreen(),
    vehicleDetails: (context) {
      final arguments = ModalRoute.of(context)?.settings.arguments;
      if (arguments is! ({SampleVehicle vehicle, bool isDemo})) {
        return const PlaceholderPage(
          title: 'Vehicle details',
          message: 'No vehicle selected',
        );
      }
      return VehicleDetailsScreen(
        vehicle: arguments.vehicle,
        isDemo: kDebugMode && arguments.isDemo,
      );
    },
    bookingForm: (context) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is! ({SampleVehicle vehicle, bool isDemo})) {
        return const PlaceholderPage(
          title: 'Booking form',
          message: 'No vehicle selected',
        );
      }
      return BookingFormScreen(
        vehicle: args.vehicle,
        isDemo: kDebugMode && args.isDemo,
      );
    },
    bookingReview: (context) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is! ({BookingDraft draft, bool isDemo})) {
        return const PlaceholderPage(
          title: 'Review booking',
          message: 'No booking draft selected',
        );
      }
      return BookingReviewScreen(
        draft: args.draft,
        isDemo: kDebugMode && args.isDemo,
      );
    },
    bookingDetails: (context) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is BookingDetailsRouteArguments) {
        return BookingDetailsScreen(
          bookingId: args.bookingId,
          isDemo: kDebugMode && args.isDemo,
          emergency: args.emergency,
          navigation: args.navigation,
        );
      }
      return BookingDetailsScreen(
        bookingId: args is ({String bookingId, bool isDemo})
            ? args.bookingId
            : '',
        isDemo:
            kDebugMode &&
            args is ({String bookingId, bool isDemo}) &&
            args.isDemo,
      );
    },
  };
}
