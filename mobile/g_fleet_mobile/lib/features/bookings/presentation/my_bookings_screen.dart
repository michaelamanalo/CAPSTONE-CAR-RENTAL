import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import 'booking_scope.dart';
import 'booking_source_gate.dart';
import '../../../core/data/customer_data_source.dart';
import '../../../core/widgets/data_source_unavailable.dart';
import 'widgets/booking_card.dart';
import '../../emergency/presentation/emergency_controller.dart';
import '../../navigation/presentation/navigation_controller.dart';

/// Embedded in the existing Home tab shell; it owns no booking records.
class MyBookingsScreen extends StatelessWidget {
  const MyBookingsScreen({
    super.key,
    required this.onBrowseVehicles,
    this.isDemo = false,
    this.emergency,
    this.navigation,
  });
  final VoidCallback onBrowseVehicles;
  final bool isDemo;
  final EmergencyController? emergency;
  final NavigationController? navigation;

  @override
  Widget build(BuildContext context) {
    final store = BookingScope.read(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        if (localBookingUnavailable(context)) {
          return const DataSourceUnavailable(
            title: 'Bookings unavailable',
            message: backendBookingUnavailable,
          );
        }
        final bookings = store.bookings.toList()
          ..sort((a, b) {
            final byTime = b.createdAt.compareTo(a.createdAt);
            return byTime != 0 ? byTime : b.id.compareTo(a.id);
          });
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTheme.dashboardMaxWidth,
            ),
            child: ListView.separated(
              key: const PageStorageKey('my-bookings'),
              padding: const EdgeInsets.all(AppTheme.pagePadding),
              itemCount: bookings.isEmpty ? 2 : bookings.length + 1,
              separatorBuilder: (context, index) =>
                  const SizedBox(height: AppTheme.fieldSpacing),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppTheme.smallSpacing,
                    children: [
                      Text(
                        'My Bookings',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const Text(
                        'Reservations saved on this device for your local customer profile. No real payments. Demo bookings last for this visit only.',
                      ),
                      if (store.storageError != null) ...[
                        Text(store.storageError!),
                        TextButton(
                          onPressed: () =>
                              store.refresh().catchError((Object _) {}),
                          child: const Text('Retry saved reservations'),
                        ),
                      ],
                    ],
                  );
                }
                if (bookings.isEmpty) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppTheme.fieldSpacing,
                    children: [
                      const Icon(Icons.event_note_outlined, size: 48),
                      Text(
                        'No bookings yet',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Browse sample vehicles to create a timed local reservation hold.',
                      ),
                      FilledButton(
                        onPressed: onBrowseVehicles,
                        child: const Text(
                          'Browse Sample Vehicles',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  );
                }
                final booking = bookings[index - 1];
                return BookingCard(
                  key: ValueKey(booking.id),
                  booking: booking,
                  emergency: emergency,
                  navigation: navigation,
                  onCreateReservation: onBrowseVehicles,
                  isDemo: isDemo,
                );
              },
            ),
          ),
        );
      },
    );
  }
}
