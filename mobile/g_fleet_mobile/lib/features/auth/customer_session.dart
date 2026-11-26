/// UI session boundary. The backend must independently authorize every request.
abstract interface class CustomerSession {
  String get displayReference;
  String? get authenticatedUserId;
}

/// Ephemeral Home visit identity. This reference carries no permissions.
final class LocalPreviewSession implements CustomerSession {
  const LocalPreviewSession(this.visitId);

  final int visitId;

  @override
  String get displayReference => 'PREVIEW-$visitId';

  @override
  String? get authenticatedUserId => null;
}
