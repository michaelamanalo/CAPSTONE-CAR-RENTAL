import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/router/app_router.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/widgets/automotive_entry.dart';
import '../../auth/presentation/customer_auth_notice.dart';

class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
