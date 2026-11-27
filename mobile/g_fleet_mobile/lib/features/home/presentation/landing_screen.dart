import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/router/app_router.dart';
import '../../../core/widgets/placeholder_page.dart';
import '../../auth/presentation/customer_auth_notice.dart';

class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PlaceholderPage(
      title: 'G-FLEET',
      message: 'Welcome to G-FLEET',
      action: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CustomerAuthNotice(),
          FilledButton(
            onPressed: () {
              if (ModalRoute.of(context)?.isCurrent != true) return;
              Navigator.of(context).pushNamed(AppRouter.home);
            },
            child: const Text('Continue'),
          ),
          if (kDebugMode)
            TextButton(
              onPressed: () {
                if (ModalRoute.of(context)?.isCurrent != true) return;
                Navigator.of(context).pushNamed(AppRouter.login);
              },
              child: const Text('Development Login'),
            ),
        ],
      ),
    );
  }
}
