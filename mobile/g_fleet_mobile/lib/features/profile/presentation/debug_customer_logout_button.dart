import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../auth/customer_auth_scope.dart';

/// Confirmation and customer build guard; provider/internal invalidation does
/// not depend on this widget. Profile omits this control for demo sessions.
class DebugCustomerLogoutButton extends StatefulWidget {
  const DebugCustomerLogoutButton({super.key});

  @override
  State<DebugCustomerLogoutButton> createState() =>
      _DebugCustomerLogoutButtonState();
}

class _DebugCustomerLogoutButtonState extends State<DebugCustomerLogoutButton> {
  bool _busy = false;

  Future<void> _logout() async {
    if (!kDebugMode || _busy || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final auth = CustomerAuthScope.maybeOf(context);
    if (auth == null || !auth.canCustomerSignOut) return;
    final epoch = auth.identityEpoch;
    final backend = auth.identity?.isBackend == true;
    setState(() => _busy = true);
    try {
      var answered = false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          void answer(bool value) {
            if (answered ||
                !dialogContext.mounted ||
                ModalRoute.of(dialogContext)?.isCurrent != true) {
              return;
            }
            answered = true;
            Navigator.pop(dialogContext, value);
          }

          return AlertDialog(
            scrollable: true,
            title: const Text('Debug logout'),
            content: Text(
              backend
                  ? 'Logging out may permanently remove access to this anonymous account. '
                        'Entering the same contact details cannot restore the original account. '
                        'Account recovery is not available.'
                  : 'End this local debug session? Saved bookings, receipts and '
                        'reference history will remain on this device.',
            ),
            actions: [
              TextButton(
                onPressed: () => answer(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => answer(true),
                child: const Text('Log out'),
              ),
            ],
          );
        },
      );
      if (confirmed != true ||
          !mounted ||
          !kDebugMode ||
          ModalRoute.of(context)?.isCurrent != true ||
          CustomerAuthScope.maybeOf(context) != auth ||
          auth.identityEpoch != epoch ||
          !auth.canCustomerSignOut) {
        return;
      }
      final signedOut = await auth.signOutFromCustomer(
        expectedIdentityEpoch: epoch,
      );
      if (!mounted) return;
      if (signedOut) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Could not log out. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();
    final auth = CustomerAuthScope.maybeOf(context);
    if (auth?.canCustomerSignOut != true) {
      return const SizedBox.shrink();
    }
    return OutlinedButton.icon(
      onPressed: _busy ? null : _logout,
      icon: const Icon(Icons.logout),
      label: const Text('Log out'),
    );
  }
}
