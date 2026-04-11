import 'dart:collection';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:local_auth/local_auth.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ExodusApp());
}

class ExodusApp extends StatelessWidget {
  const ExodusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Exodus Attendance',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const WebWrapper(url: 'https://exodus-nsji.onrender.com'),
      debugShowCheckedModeBanner: false,
    );
  }
}

class WebWrapper extends StatefulWidget {
  final String url;
  const WebWrapper({super.key, required this.url});

  @override
  State<WebWrapper> createState() => _WebWrapperState();
}

class _WebWrapperState extends State<WebWrapper> {
  InAppWebViewController? webViewController;
  final LocalAuthentication auth = LocalAuthentication();
  bool isLoading = true;
  double loadingProgress = 0;

  // JavaScript to inject that makes WebAuthn appear supported and bridges
  // the fingerprint prompt to the Flutter native layer via a message handler.
  String get _biometricBridgeJS => '''
    (function() {
      // Signal to the page that biometric IS supported (override WebView limitation)
      if (!window.PublicKeyCredential) {
        window.PublicKeyCredential = function() {};
        window.PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable =
          function() { return Promise.resolve(true); };
      }

      // Store original credentials API or create a polyfill shell
      if (!navigator.credentials) {
        navigator.credentials = {};
      }

      // Intercept navigator.credentials.create() for WebAuthn registration
      navigator.credentials.create = function(options) {
        return new Promise(function(resolve, reject) {
          // Store the resolve/reject so Flutter can call back
          window._webauthnResolve = resolve;
          window._webauthnReject = reject;
          window._webauthnOptions = options;

          // Ask Flutter to trigger native biometric
          window.flutter_inappwebview.callHandler(
            'nativeBiometricRequest',
            JSON.stringify({
              type: 'create',
              rpId: options.publicKey?.rp?.id || '',
              rpName: options.publicKey?.rp?.name || '',
              userId: options.publicKey?.user?.id ? _bufferToBase64(options.publicKey.user.id) : '',
              userName: options.publicKey?.user?.name || '',
              challenge: options.publicKey?.challenge ? _bufferToBase64(options.publicKey.challenge) : ''
            })
          );
        });
      };

      // Intercept navigator.credentials.get() for WebAuthn authentication
      navigator.credentials.get = function(options) {
        return new Promise(function(resolve, reject) {
          window._webauthnGetResolve = resolve;
          window._webauthnGetReject = reject;

          window.flutter_inappwebview.callHandler(
            'nativeBiometricRequest',
            JSON.stringify({
              type: 'get',
              rpId: options.publicKey?.rpId || '',
              challenge: options.publicKey?.challenge ? _bufferToBase64(options.publicKey.challenge) : ''
            })
          );
        });
      };

      // Helper: ArrayBuffer to base64
      function _bufferToBase64(buffer) {
        try {
          var bytes = new Uint8Array(buffer);
          var binary = '';
          for (var i = 0; i < bytes.length; i++) {
            binary += String.fromCharCode(bytes[i]);
          }
          return btoa(binary);
        } catch(e) {
          return '';
        }
      }

      console.log('[Exodus] Biometric bridge injected successfully');
    })();
  ''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Stack(
          children: [
            InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(widget.url)),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                domStorageEnabled: true,
                databaseEnabled: true,
                useShouldOverrideUrlLoading: false,
                mediaPlaybackRequiresUserGesture: false,
                allowFileAccessFromFileURLs: true,
                allowUniversalAccessFromFileURLs: true,
                geolocationEnabled: true,
                // Improved WebView rendering
                useHybridComposition: true,
                supportMultipleWindows: false,
                javaScriptCanOpenWindowsAutomatically: false,
              ),
              initialUserScripts: UnmodifiableListView<UserScript>([
                UserScript(
                  source: _biometricBridgeJS,
                  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                )
              ]),
              onWebViewCreated: (controller) {
                webViewController = controller;

                // Register the handler that Flutter will call when biometric is needed
                controller.addJavaScriptHandler(
                  handlerName: 'nativeBiometricRequest',
                  callback: (args) async {
                    final requestData = args.isNotEmpty ? args[0] : '';
                    await _handleNativeBiometric(requestData);
                  },
                );
              },
              onLoadStart: (controller, url) {
                setState(() {
                  isLoading = true;
                  loadingProgress = 0;
                });
              },
              onProgressChanged: (controller, progress) {
                setState(() {
                  loadingProgress = progress / 100;
                  if (progress == 100) isLoading = false;
                });
              },
              onLoadStop: (controller, url) async {
                setState(() => isLoading = false);
                // Inject the biometric bridge JavaScript on every page load
                await controller.evaluateJavascript(source: _biometricBridgeJS);
              },
              onGeolocationPermissionsShowPrompt: (controller, origin) async {
                return GeolocationPermissionShowPromptResponse(
                  origin: origin,
                  allow: true,
                  retain: true,
                );
              },
              onPermissionRequest: (controller, request) async {
                return PermissionResponse(
                  resources: request.resources,
                  action: PermissionResponseAction.GRANT,
                );
              },
              onConsoleMessage: (controller, consoleMessage) {
                debugPrint('[WebView Console] ${consoleMessage.message}');
              },
            ),
            // Loading overlay with progress bar
            if (isLoading)
              Container(
                color: Colors.white,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // App icon/logo
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF6366F1).withOpacity(0.3),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.location_on_rounded,
                          size: 40,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Exodus',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1F2937),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Attendance System',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[500],
                        ),
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: 200,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: loadingProgress,
                            backgroundColor: Colors.grey[200],
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFF6366F1),
                            ),
                            minHeight: 4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Handles the native biometric authentication request from the WebView.
  Future<void> _handleNativeBiometric(String requestDataJson) async {
    try {
      final Map<String, dynamic> requestData = jsonDecode(requestDataJson);
      final String type = requestData['type'] ?? 'create';

      // Check if biometrics are available on this device
      final bool canAuthenticate = await auth.canCheckBiometrics;
      final bool isDeviceSupported = await auth.isDeviceSupported();

      if (!canAuthenticate && !isDeviceSupported) {
        _rejectWebAuthn(type, 'No biometric hardware available on this device.');
        return;
      }

      // Prompt the user for biometric authentication
      final bool didAuthenticate = await auth.authenticate(
        localizedReason: type == 'create'
            ? 'Register your fingerprint for Exodus attendance'
            : 'Verify your identity for attendance',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,  // Allow PIN/pattern as fallback
        ),
      );

      if (didAuthenticate) {
        if (type == 'create') {
          await _resolveWebAuthnCreate(requestData);
        } else {
          await _resolveWebAuthnGet(requestData);
        }
      } else {
        _rejectWebAuthn(type, 'Authentication was cancelled or timed out.');
      }
    } on PlatformException catch (e) {
      _rejectWebAuthn('create', e.message ?? 'Biometric authentication error');
    } catch (e) {
      _rejectWebAuthn('create', 'Unexpected error: $e');
    }
  }

  /// After successful native biometric auth, construct a synthetic WebAuthn
  /// credential response and resolve the JavaScript promise.
  Future<void> _resolveWebAuthnCreate(Map<String, dynamic> requestData) async {
    // Generate a unique credential ID based on timestamp + device info
    final String credentialId = base64Url.encode(
      utf8.encode('exodus-mobile-${DateTime.now().millisecondsSinceEpoch}'),
    );

    // Build a synthetic attestation response that the Django backend can process
    // The server-side needs to be updated to accept this "native-bridge" attestation
    final String js = '''
      (function() {
        if (window._webauthnResolve) {
          // Create a synthetic credential object
          var credId = "$credentialId";
          var rawIdBytes = Uint8Array.from(atob(credId.replace(/-/g,'+').replace(/_/g,'/')), c => c.charCodeAt(0));

          // Minimal CBOR-encoded attestation for "none" format
          // This is a simplified attestation that the server should accept
          var clientDataObj = {
            type: "webauthn.create",
            challenge: "${requestData['challenge'] ?? ''}",
            origin: window.location.origin,
            crossOrigin: false
          };
          var clientDataJSON = new TextEncoder().encode(JSON.stringify(clientDataObj));

          // Create a minimal attestation object (authData + fmt + attStmt)
          // For native bridge, we send a flag indicating native-verified
          var attestationObj = new Uint8Array([
            0xa3, // CBOR map(3)
            0x63, 0x66, 0x6d, 0x74, // "fmt"
            0x64, 0x6e, 0x6f, 0x6e, 0x65, // "none"
            0x67, 0x61, 0x74, 0x74, 0x53, 0x74, 0x6d, 0x74, // "attStmt"
            0xa0, // empty map
            0x68, 0x61, 0x75, 0x74, 0x68, 0x44, 0x61, 0x74, 0x61, // "authData"
            0x58, 0x25, // bytes(37) minimal auth data
            // 32 bytes rpIdHash (zeros for native bridge)
            0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
            0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
            // 1 byte flags (UP=1, UV=1, AT=0, ED=0) = 0x05
            0x05,
            // 4 bytes signCount
            0,0,0,0
          ]);

          var credential = {
            id: credId,
            rawId: rawIdBytes.buffer,
            type: 'public-key',
            response: {
              clientDataJSON: clientDataJSON.buffer,
              attestationObject: attestationObj.buffer,
              getTransports: function() { return ['internal']; }
            },
            getClientExtensionResults: function() { return {}; },
            authenticatorAttachment: 'platform'
          };

          window._webauthnResolve(credential);
          window._webauthnResolve = null;
        }
      })();
    ''';
    await webViewController?.evaluateJavascript(source: js);
  }

  /// Resolve a WebAuthn get (authentication) request
  Future<void> _resolveWebAuthnGet(Map<String, dynamic> requestData) async {
    final String js = '''
      (function() {
        if (window._webauthnGetResolve) {
          var clientDataObj = {
            type: "webauthn.get",
            challenge: "${requestData['challenge'] ?? ''}",
            origin: window.location.origin,
            crossOrigin: false
          };
          var clientDataJSON = new TextEncoder().encode(JSON.stringify(clientDataObj));

          var authData = new Uint8Array([
            0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
            0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
            0x05,
            0,0,0,1
          ]);

          var assertion = {
            id: 'exodus-native-bridge',
            rawId: new TextEncoder().encode('exodus-native-bridge').buffer,
            type: 'public-key',
            response: {
              clientDataJSON: clientDataJSON.buffer,
              authenticatorData: authData.buffer,
              signature: new Uint8Array(64).buffer,
              userHandle: null
            },
            getClientExtensionResults: function() { return {}; },
            authenticatorAttachment: 'platform'
          };

          window._webauthnGetResolve(assertion);
          window._webauthnGetResolve = null;
        }
      })();
    ''';
    await webViewController?.evaluateJavascript(source: js);
  }

  /// Reject the WebAuthn promise with an error message
  void _rejectWebAuthn(String type, String message) {
    final handler = type == 'create' ? '_webauthnReject' : '_webauthnGetReject';
    webViewController?.evaluateJavascript(
      source: '''
        if (window.$handler) {
          window.$handler(new DOMException("$message", "NotAllowedError"));
          window.$handler = null;
        }
      ''',
    );
  }
}
