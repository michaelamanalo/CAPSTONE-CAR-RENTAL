import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/references/reference_label.dart';
import '../../../core/references/local_fixture_references.dart';
import '../customer_profile_controller.dart';
import '../../../core/development/development_seed_controller.dart';
import '../../../core/development/development_tools.dart';
import '../../auth/customer_session.dart';
import '../../auth/demo/demo_customer_session.dart';
import '../../auth/customer_auth_scope.dart';
import '../../auth/presentation/customer_auth_notice.dart';
import '../../messages/presentation/messaging_controller.dart';
import '../../emergency/presentation/emergency_controller.dart';

/// Presentation only: Home retains ownership of identity, navigation and cleanup.
class CustomerProfileScreen extends StatelessWidget {
  const CustomerProfileScreen({
    super.key,
    this.demoSession,
    this.development,
    this.messaging,
    this.emergency,
    required this.session,
    required this.onViewBookings,
    required this.onExitDemo,
  });

  final DemoCustomerSession? demoSession;
  final DevelopmentSeedController? development;
  final MessagingController? messaging;
  final EmergencyController? emergency;
  final CustomerSession session;
  final VoidCallback onViewBookings;
  final VoidCallback onExitDemo;

  Widget _section(BuildContext context, String title, List<Widget> children) =>
      Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.fieldSpacing),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTheme.fieldSpacing,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              ...children,
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final customer = kDebugMode ? demoSession?.customer : null;
    final profile = customer == null
        ? CustomerProfileScope.maybeOf(context)?.profile
        : null;
    final verifiedId = CustomerAuthScope.maybeOf(context)?.verifiedUserId;
    return SingleChildScrollView(
      key: const PageStorageKey('customer-profile'),
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppTheme.dashboardMaxWidth,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppTheme.sectionSpacing,
            children: [
              Text(
                'Customer Profile',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Align(
                child: CircleAvatar(
                  radius: 32,
                  child: Icon(
                    customer == null ? Icons.person_outline : Icons.person,
                    size: 32,
                    semanticLabel: customer == null
                        ? 'Guest avatar'
                        : 'Demo avatar',
                  ),
                ),
              ),
              _section(context, 'Account information', [
                if (customer == null && profile != null) ...[
                  Text(
                    profile.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(profile.email),
                  Text(profile.phoneNumber),
                  ReferenceLabel(
                    label: 'Customer reference',
                    value: profile.referenceId,
                    local: profile.isLocal,
                    copyLabel: 'Copy customer reference',
                  ),
                  Text(
                    profile.isLocal
                        ? 'Local preview session'
                        : 'Customer profile',
                  ),
                  const Text(
                    'Contact details are unverified and cannot recover a lost anonymous account.',
                  ),
                  if (profile.isLocal)
                    const Text(
                      'Local customer role. Development data saved unencrypted on this device.',
                    ),
                  const CustomerAuthNotice(),
                ] else if (customer == null) ...[
                  Text(
                    verifiedId == null
                        ? 'Local preview session'
                        : 'Customer identity',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (verifiedId == null)
                    const Text(
                      'You are browsing without signing in. No authenticated account is active.',
                    ),
                  const ReferenceLabel(label: 'Customer reference'),
                  const CustomerAuthNotice(),
                ] else ...[
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(label: Text('Demo Customer')),
                  ),
                  Text(
                    customer.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(customer.email),
                  const ReferenceLabel(
                    label: 'Customer reference',
                    value: LocalFixtureReferences.customer,
                    local: true,
                    copyLabel: 'Copy customer reference',
                  ),
                  const Text(
                    'Temporary local demonstration account. No real authentication or backend access.',
                  ),
                ],
              ]),
              FilledButton(
                onPressed: onViewBookings,
                child: const Text('My Bookings', textAlign: TextAlign.center),
              ),
              _section(context, 'Help and support', [
                const Text(
                  'Speak with staff at the rental shop for assistance. In-app support is unavailable.',
                ),
              ]),
              if (customer != null)
                OutlinedButton(
                  onPressed: onExitDemo,
                  child: const Text('Exit Demo'),
                ),
              if (verifiedId != null || (kDebugMode && customer == null))
                OutlinedButton.icon(
                  onPressed: () async {
                    final auth = CustomerAuthScope.maybeOf(context);
                    if (auth == null) return;
                    if (await auth.signOut() && context.mounted) {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                    } else if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not log out. Please try again.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Log out'),
                ),
              if (kDebugMode &&
                  development != null &&
                  CustomerAuthScope.maybeOf(context)?.identity?.isBackend !=
                      true)
                DevelopmentTools(
                  controller: development!,
                  messaging: messaging,
                  emergency: emergency,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
