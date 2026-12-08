import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../auth/customer_auth_scope.dart';
import '../../auth/demo/demo_customer_session.dart';
import '../../auth/presentation/customer_auth_notice.dart';
import '../../auth/presentation/registration_screen.dart';
import '../customer_profile_controller.dart';

/// Shared entry boundary for named routes and directly constructed Home.
class CustomerEntryGate extends StatelessWidget {
  const CustomerEntryGate({super.key, required this.builder, this.demoSession});
  final WidgetBuilder builder;
  final DemoCustomerSession? demoSession;
  @override
  Widget build(BuildContext context) {
    final controller = CustomerProfileScope.maybeOf(context);
    final backend =
        CustomerAuthScope.maybeOf(context)?.identity?.isBackend == true ||
        controller?.owner?.isBackend == true;
    final genuineDemo = kDebugMode && !backend && demoSession?.customer != null;
    if (genuineDemo) controller?.demoSession = demoSession;
    final enter =
        genuineDemo ||
        (!backend && controller?.demoActive == true) ||
        controller?.complete == true;
    final retain = enter || controller?.profile != null;
    final registrationOwner = controller?.owner;
    final needsRegistration =
        !enter && registrationOwner != null && controller?.profile == null;
    return Stack(
      children: [
        if (retain)
          Offstage(
            offstage: !enter,
            child: TickerMode(enabled: enter, child: builder(context)),
          ),
        if (needsRegistration)
          Offstage(
            key: ValueKey((
              registrationOwner.userId,
              registrationOwner.isBackend,
            )),
            offstage: controller?.accessAllowed != true,
            child: TickerMode(
              enabled: controller?.accessAllowed == true,
              child: const RegistrationScreen(),
            ),
          ),
        if (!enter && (!needsRegistration || controller?.accessAllowed != true))
          _blocked(context, controller),
      ],
    );
  }

  Widget _blocked(BuildContext context, CustomerProfileController? controller) {
    final auth = CustomerAuthScope.maybeOf(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Customer access required'),
                const CustomerAuthNotice(),
                if (controller?.loading == true)
                  const LinearProgressIndicator(),
                if (controller?.error case final message?) Text(message),
                if (controller?.loading != true)
                  TextButton(
                    onPressed: () {
                      controller?.retry();
                      if (auth != null) controller?.syncAuth(auth);
                    },
                    child: const Text('Retry customer profile'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
