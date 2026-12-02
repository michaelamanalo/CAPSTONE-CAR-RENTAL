import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../customer_auth.dart';
import 'customer_identity_history.dart';

final class SupabaseAuthConfiguration {
  const SupabaseAuthConfiguration({
    required this.url,
    required this.publicKey,
    required this.approved,
    this.turnstileSiteKey = '',
  });
  const SupabaseAuthConfiguration.environment()
    : url = const String.fromEnvironment('SUPABASE_URL'),
      publicKey = const String.fromEnvironment('SUPABASE_PUBLIC_KEY'),
      approved = const bool.fromEnvironment('SUPABASE_AUTH_APPROVED'),
      turnstileSiteKey = const String.fromEnvironment('TURNSTILE_SITE_KEY');
  final String url;
  final String publicKey;
  final bool approved;
  final String turnstileSiteKey;

  bool get usable {
    final uri = Uri.tryParse(url);
    if (!approved ||
        turnstileSiteKey.trim().isEmpty ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return false;
    }
    if (publicKey.startsWith('sb_publishable_') && publicKey.length > 20) {
      return true;
    }
    // Legacy anon JWT is public configuration. Reject privileged role keys.
    try {
      final parts = publicKey.split('.');
      if (parts.length != 3) return false;
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return payload is Map && payload['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }

  CustomerAuthRepository createRepository({
    CaptchaTokenSupplier? captchaTokenSupplier,
  }) => usable && captchaTokenSupplier != null
      ? SupabaseCustomerAuthRepository(
          this,
          captchaTokenSupplier: captchaTokenSupplier,
        )
      : const UnconfiguredAuthRepository();
}

/// Observe only presence, keeping all serialization/persistence inside the SDK.
final class _ObservedStorage extends SharedPreferencesLocalStorage {
  _ObservedStorage(String key) : super(persistSessionKey: key);
  bool everHadSession = false;
  @override
  Future<void> initialize() async {
    await super.initialize();
    everHadSession = everHadSession || await hasAccessToken();
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    everHadSession = true;
    await super.persistSession(persistSessionString);
  }
}

final class SupabaseCustomerAuthRepository implements CustomerAuthRepository {
  SupabaseCustomerAuthRepository(
    this.configuration, {
    required this.captchaTokenSupplier,
  });

  /// Test seam for an SDK client whose HTTP transport is entirely mocked.
  SupabaseCustomerAuthRepository.withClient(
    SupabaseClient client, {
    this.history,
    this.captchaTokenSupplier,
  }) : configuration = const SupabaseAuthConfiguration(
         url: '',
         publicKey: '',
         approved: false,
       ),
       _client = client,
       _initialization = Future.value();
  final SupabaseAuthConfiguration configuration;
  final CaptchaTokenSupplier? captchaTokenSupplier;
  SupabaseClient? _client;
  _ObservedStorage? _storage;
  CustomerIdentityHistory? history;
  Future<void>? _initialization;
  bool _disposed = false;

  /// Resolve lazily only after authentication initialized the shared SDK client.
  SupabaseClient get customerProfileClient {
    if (_disposed || _client == null) {
      throw const CustomerAuthFailure(CustomerAuthStatus.error);
    }
    return _client!;
  }

  @override
  Stream<CustomerIdentity?> get changes => _client!.auth.onAuthStateChange
      .where(
        (event) =>
            event.event == AuthChangeEvent.signedOut || event.session != null,
      )
      .map((event) {
        if (event.event == AuthChangeEvent.signedOut) return null;
        final identity = _identity(event.session);
        if (identity == null) {
          throw const CustomerAuthFailure(
            CustomerAuthStatus.networkUnavailable,
          );
        }
        return identity;
      });

  CustomerIdentity? _identity(Session? session) {
    if (session == null) return null;
    if (!session.user.isAnonymous) {
      throw const CustomerAuthFailure(
        CustomerAuthStatus.error,
        identityInvalidated: true,
      );
    }
    if (session.isExpired) return null;
    return CustomerIdentity(session.user.id, isBackend: true);
  }

  @override
  Future<void> initialize() => _initialization ??= _initialize().catchError((
    Object error,
  ) async {
    try {
      if (Supabase.instance.isInitialized) await Supabase.instance.dispose();
    } catch (_) {
      // Partial initialization may have failed before a client was allocated.
    }
    _client = null;
    _initialization = null;
    throw error;
  });
  Future<void> _initialize() async {
    if (!configuration.usable) {
      throw const CustomerAuthFailure(
        CustomerAuthStatus.configurationUnavailable,
      );
    }
    final host = Uri.parse(configuration.url).host;
    history = await CustomerIdentityHistory.load(host);
    _storage = _ObservedStorage('sb-$host-customer-auth');
    await Supabase.initialize(
      url: configuration.url,
      publishableKey: configuration.publicKey,
      debug: false,
      authOptions: FlutterAuthClientOptions(
        localStorage: _storage,
        detectSessionInUri: false,
      ),
    );
    if (_disposed) {
      await Supabase.instance.dispose();
      return;
    }
    _client = Supabase.instance.client;
    if (_storage!.everHadSession) await history!.recordAttempt();
  }

  Future<T> _guard<T>(Future<T> Function() operation) async {
    try {
      return await operation().timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const CustomerAuthFailure(CustomerAuthStatus.networkUnavailable);
    } on SocketException {
      throw const CustomerAuthFailure(CustomerAuthStatus.networkUnavailable);
    } on AuthRetryableFetchException {
      throw const CustomerAuthFailure(CustomerAuthStatus.networkUnavailable);
    } on AuthException {
      throw const CustomerAuthFailure(CustomerAuthStatus.error);
    }
  }

  @override
  Future<CustomerIdentity?> restore() => _guard(() async {
    final session = _client!.auth.currentSession;
    if (session != null) {
      if (!session.user.isAnonymous) {
        throw const CustomerAuthFailure(
          CustomerAuthStatus.error,
          identityInvalidated: true,
        );
      }
      if (session.isExpired) {
        final refreshed = await _client!.auth.refreshSession();
        final identity = _identity(refreshed.session);
        if (identity == null) {
          throw const CustomerAuthFailure(CustomerAuthStatus.recoveryRequired);
        }
        return identity;
      }
      return _identity(session);
    }
    if (_storage?.everHadSession == true || history?.mayExist == true) {
      throw const CustomerAuthFailure(CustomerAuthStatus.recoveryRequired);
    }
    return null;
  });

  @override
  Future<CustomerIdentity> establish() async {
    // CAPTCHA is requested only after restore() found no restorable identity.
    // The ephemeral value is kept in this stack frame and sent only in the SDK
    // request body; it is never persisted or logged.
    String? captchaToken;
    try {
      captchaToken = await captchaTokenSupplier?.requestToken().timeout(
        const Duration(minutes: 4, seconds: 30),
      );
    } on CustomerAuthFailure {
      rethrow;
    } on TimeoutException {
      throw const CustomerAuthFailure(
        CustomerAuthStatus.verificationCancelled,
        retrySafe: true,
      );
    } catch (_) {
      throw const CustomerAuthFailure(
        CustomerAuthStatus.verificationCancelled,
        retrySafe: true,
      );
    }
    if (captchaToken == null ||
        captchaToken.isEmpty ||
        captchaToken.length > 2048) {
      throw CustomerAuthFailure(
        captchaTokenSupplier == null
            ? CustomerAuthStatus.configurationUnavailable
            : CustomerAuthStatus.verificationCancelled,
        retrySafe: true,
      );
    }
    return _guard(() async {
      await history?.recordAttempt();
      AuthResponse response;
      try {
        response = await _client!.auth.signInAnonymously(
          captchaToken: captchaToken,
        );
      } on AuthException catch (error) {
        if (error is! AuthRetryableFetchException &&
            ['400', '401', '403', '422', '429'].contains(error.statusCode)) {
          await history?.rejectAttempt();
          throw const CustomerAuthFailure(
            CustomerAuthStatus.error,
            signupRejected: true,
          );
        }
        rethrow;
      }
      final identity = _identity(response.session);
      if (identity == null) {
        throw const CustomerAuthFailure(CustomerAuthStatus.error);
      }
      return identity;
    });
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    if (_client != null) {
      if (_storage == null) {
        await _client!.dispose();
      } else {
        await Supabase.instance.dispose();
      }
    }
  }
}
