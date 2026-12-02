import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../customer_auth.dart';

/// Opens a user-mediated Turnstile challenge and returns its one-time token.
final class TurnstileTokenSupplier implements CaptchaTokenSupplier {
  const TurnstileTokenSupplier({
    required this.navigatorState,
    required this.siteKey,
    required this.baseUri,
  });

  final NavigatorState? Function() navigatorState;
  final String siteKey;
  final Uri baseUri;

  @override
  Future<String?> requestToken() async {
    final navigator = navigatorState();
    if (navigator == null ||
        siteKey.trim().isEmpty ||
        baseUri.scheme != 'https' ||
        baseUri.host.isEmpty ||
        baseUri.userInfo.isNotEmpty ||
        baseUri.hasQuery ||
        baseUri.hasFragment) {
      throw const CustomerAuthFailure(
        CustomerAuthStatus.configurationUnavailable,
        retrySafe: true,
      );
    }
    return navigator.push<String>(
      MaterialPageRoute<String>(
        builder: (_) =>
            TurnstileChallengeScreen(siteKey: siteKey, baseUri: baseUri),
      ),
    );
  }
}

typedef TurnstileViewBuilder = Widget Function({
  required Key key,
  required ValueChanged<String> onToken,
  required VoidCallback onExpired,
  required VoidCallback onError,
});

class TurnstileChallengeScreen extends StatefulWidget {
  const TurnstileChallengeScreen({
    super.key,
    required this.siteKey,
    required this.baseUri,
    @visibleForTesting this.viewBuilder,
  });

  final String siteKey;
  final Uri baseUri;
  @visibleForTesting
  final TurnstileViewBuilder? viewBuilder;

  @override
  State<TurnstileChallengeScreen> createState() =>
      _TurnstileChallengeScreenState();
}

class _TurnstileChallengeScreenState extends State<TurnstileChallengeScreen> {
  static const _challengeTimeout = Duration(minutes: 2);
  static const _lifetimeLimit = Duration(minutes: 4);
  Timer? _timeout;
  Timer? _lifetimeTimeout;
  int _attempt = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    _startTimeout();
    _lifetimeTimeout = Timer(_lifetimeLimit, () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _startTimeout() {
    _timeout?.cancel();
    _timeout = Timer(_challengeTimeout, () {
      if (mounted) {
        setState(() => _message = 'Verification expired. Try again.');
      }
    });
  }

  void _retry() {
    setState(() {
      _attempt++;
      _message = null;
    });
    _startTimeout();
  }

  void _finish(String token) {
    if (token.isEmpty || token.length > 2048) {
      _fail('Verification could not be completed. Try again.');
      return;
    }
    _timeout?.cancel();
    Navigator.of(context).pop(token);
  }

  void _fail(String message) {
    _timeout?.cancel();
    if (mounted) setState(() => _message = message);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _lifetimeTimeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view =
        widget.viewBuilder?.call(
          key: ValueKey(_attempt),
          onToken: _finish,
          onExpired: () => _fail('Verification expired. Try again.'),
          onError: () => _fail(
            'Verification is unavailable. Check your connection and try again.',
          ),
        ) ??
        _TurnstileWebView(
          key: ValueKey(_attempt),
          siteKey: widget.siteKey,
          baseUri: widget.baseUri,
          onToken: _finish,
          onExpired: () => _fail('Verification expired. Try again.'),
          onError: () => _fail(
            'Verification is unavailable. Check your connection and try again.',
          ),
        );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Security check'),
        leading: IconButton(
          tooltip: 'Cancel verification',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Complete the security check to continue.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  SizedBox(height: 180, child: view),
                  if (_message case final message?) ...[
                    const SizedBox(height: 12),
                    Text(message, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TurnstileWebView extends StatefulWidget {
  const _TurnstileWebView({
    super.key,
    required this.siteKey,
    required this.baseUri,
    required this.onToken,
    required this.onExpired,
    required this.onError,
  });

  final String siteKey;
  final Uri baseUri;
  final ValueChanged<String> onToken;
  final VoidCallback onExpired;
  final VoidCallback onError;

  @override
  State<_TurnstileWebView> createState() => _TurnstileWebViewState();
}

class _TurnstileWebViewState extends State<_TurnstileWebView> {
  late final WebViewController _controller;

  String get _html =>
      '''
<!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">
<script>
window.turnstileLoaded = function() {
  turnstile.render('#turnstile', {
    sitekey: ${jsonEncode(widget.siteKey)},
    callback: function(token) { Turnstile.postMessage(JSON.stringify({type:'token', value:token})); },
    'expired-callback': function() { Turnstile.postMessage(JSON.stringify({type:'expired'})); },
    'error-callback': function() { Turnstile.postMessage(JSON.stringify({type:'error'})); }
  });
};
</script><script src="https://challenges.cloudflare.com/turnstile/v0/api.js?onload=turnstileLoaded&render=explicit" async defer></script>
<style>body{margin:0;padding:8px;font-family:system-ui,sans-serif;background:transparent;color:#fff}</style>
</head><body><div id="turnstile"></div></body></html>
''';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'Turnstile',
        onMessageReceived: (message) {
          try {
            final event = jsonDecode(message.message) as Map<String, dynamic>;
            switch (event['type']) {
              case 'token':
                final value = event['value'];
                if (value is String) widget.onToken(value);
                break;
              case 'expired':
                widget.onExpired();
                break;
              case 'error':
                widget.onError();
                break;
            }
          } catch (_) {
            widget.onError();
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null || uri.scheme == 'about') {
              return NavigationDecision.navigate;
            }
            // Keep the top-level document on the configured origin. Only the
            // provider's HTTPS challenge frame may load cross-origin.
            if (request.isMainFrame &&
                uri.scheme == widget.baseUri.scheme &&
                uri.host == widget.baseUri.host &&
                uri.port == widget.baseUri.port) {
              return NavigationDecision.navigate;
            }
            if (!request.isMainFrame &&
                uri.scheme == 'https' &&
                uri.host == 'challenges.cloudflare.com') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            final controller = _controller.platform;
            final cookies = WebViewCookieManager().platform;
            if (controller is AndroidWebViewController &&
                cookies is AndroidWebViewCookieManager) {
              unawaited(cookies.setAcceptThirdPartyCookies(controller, true));
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) widget.onError();
          },
        ),
      )
      ..loadHtmlString(_html, baseUrl: widget.baseUri.origin);
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _controller);
}
