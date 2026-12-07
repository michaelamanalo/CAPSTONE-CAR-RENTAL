import 'package:flutter/widgets.dart';

import '../data/notification_repository.dart';

/// One writer per app instance, shared across Home visits and local owners.
class NotificationRepositoryScope extends InheritedWidget {
  const NotificationRepositoryScope({
    super.key,
    required this.repository,
    required super.child,
  });
  final NotificationRepository repository;
  static NotificationRepository? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<NotificationRepositoryScope>()
      ?.repository;
  @override
  bool updateShouldNotify(NotificationRepositoryScope oldWidget) =>
      repository != oldWidget.repository;
}
