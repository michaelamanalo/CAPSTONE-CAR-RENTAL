import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/router/app_router.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/automotive_entry.dart';
import '../../auth/presentation/customer_auth_notice.dart';
import '../../profile/customer_profile_controller.dart';
import '../../auth/customer_auth_scope.dart';
import '../../auth/customer_auth.dart';

class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  bool _autoForwarded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile = CustomerProfileScope.maybeOf(context);
    final auth = CustomerAuthScope.maybeOf(context);
    final backendReady =
        auth?.identity?.isBackend == true &&
        auth?.status == CustomerAuthStatus.authenticated;
    if (!_autoForwarded &&
        (backendReady ||
            (profile?.complete == true && profile?.restored == true))) {
      _autoForwarded = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            ModalRoute.of(context)?.isCurrent == true &&
            (CustomerProfileScope.maybeOf(context)?.complete == true ||
                (CustomerAuthScope.maybeOf(context)?.identity?.isBackend ==
                        true &&
                    CustomerAuthScope.maybeOf(context)?.status ==
                        CustomerAuthStatus.authenticated))) {
          Navigator.of(context).pushNamed(AppRouter.home);
        }
      });
    }
    return Scaffold(
      body: SafeArea(
        child: AutomotiveEntry(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppTheme.pagePadding),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppTheme.formMaxWidth,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AutomotiveBrand(),
                    const SizedBox(height: 40),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppTheme.pagePadding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Welcome to G-FLEET',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall,
                            ),
                            const SizedBox(height: AppTheme.sectionSpacing),
                            const CustomerAuthNotice(),
                            const SizedBox(height: AppTheme.fieldSpacing),
                            FilledButton(
                              onPressed: () {
                                if (ModalRoute.of(context)?.isCurrent != true) {
                                  return;
                                }
                                Navigator.of(context).pushNamed(AppRouter.home);
                              },
                              child: const Text('Continue'),
                            ),
                            if (kDebugMode)
                              TextButton(
                                onPressed: () {
                                  if (ModalRoute.of(context)?.isCurrent !=
                                      true) {
                                    return;
                                  }
                                  Navigator.of(context)
                                      .pushNamed(AppRouter.login);
                                },
                                child: const Text('Development Login'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
