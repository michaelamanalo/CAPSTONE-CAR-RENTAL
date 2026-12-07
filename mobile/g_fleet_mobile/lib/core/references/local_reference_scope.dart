import 'package:flutter/widgets.dart';

import 'local_reference_registry.dart';

class LocalReferenceScope extends InheritedWidget {
  const LocalReferenceScope({
    super.key,
    required this.registry,
    required super.child,
  });
  final LocalReferenceRegistry registry;
  static LocalReferenceRegistry? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LocalReferenceScope>()?.registry;
  @override
  bool updateShouldNotify(LocalReferenceScope oldWidget) =>
      registry != oldWidget.registry;
}
