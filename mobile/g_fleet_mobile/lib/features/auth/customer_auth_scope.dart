import 'package:flutter/widgets.dart';

import 'customer_auth_controller.dart';

class CustomerAuthScope extends InheritedNotifier<CustomerAuthController> {
  const CustomerAuthScope({
    super.key,
    required CustomerAuthController controller,
    required super.child,
  }) : super(notifier: controller);
  static CustomerAuthController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CustomerAuthScope>()?.notifier;
}
