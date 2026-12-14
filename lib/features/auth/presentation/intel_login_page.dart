import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/cookie_getter.dart';
import '../domain/intel_session.dart';

class IntelLoginPage extends ConsumerStatefulWidget {
  const IntelLoginPage({super.key});

  @override
  ConsumerState<IntelLoginPage> createState() => _IntelLoginPageState();
}

class _IntelLoginPageState extends ConsumerState<IntelLoginPage> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _isExtracting = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) async {
            setState(() {
              _isLoading = false;
            });

            // Automatically check if login is complete (window.PLAYER exists)
            if (!_isExtracting) {
              try {
                final playerCheck = await _controller
                    .runJavaScriptReturningResult(
                      'typeof window.PLAYER !== "undefined" && window.PLAYER !== null',
                    );
                if (playerCheck.toString() == 'true') {
                  setState(() {
                    _isExtracting = true;
                  });
                  await _extractSessionAndFinish();
                  return;
                }
              } catch (_) {}
            }

            await _controller.runJavaScript('''
              (function() {
                let meta = document.querySelector('meta[name="viewport"]');
                if (!meta) {
                  meta = document.createElement('meta');
                  meta.name = 'viewport';
                  document.head.appendChild(meta);
                }
                meta.content = 'width=device-width, initial-scale=1.0, maximum-scale=3.0, user-scalable=yes';

                const style = document.createElement('style');
                style.innerHTML = `
                  body { -webkit-text-size-adjust: 100%; }
                  #dashboard_container {display: flex;flex-direction: column;min-width: 245px;min-height: 365px;}
                  .button {margin: 5px 10%;padding: 0;}
                  #dashboard_container a {display: block;padding: 10px 15px;}
                `;
                document.head.appendChild(style);
              })();
            ''');
          },
        ),
      )
      ..loadRequest(Uri.parse('https://intel.ingress.com'));
  }

  Future<void> _extractSessionAndFinish() async {
    try {
      final cookieString = await CookieGetter.getCookies(
        'https://intel.ingress.com',
      );
      developer.log(
        'Extracted cookie string length: ${cookieString.length}',
        name: 'IntelLogin',
      );

      String? csrfToken;
      for (final part in cookieString.split(';')) {
        final pair = part.trim().split('=');
        if (pair.length >= 2 && pair[0] == 'csrftoken') {
          csrfToken = pair.sublist(1).join('=');
        }
      }
      developer.log('Extracted CSRF token: $csrfToken', name: 'IntelLogin');

      final versionResult = await _controller.runJavaScriptReturningResult('''
        (function() {
          const reVersion = /"X-CSRFToken".*[a-z]\\.v="([a-f0-9]{40})";/;
          const minified = /^[a-zA-Z\$][a-zA-Z\$0-9]?\$/;

          for (let topLevel in window) {
            try {
              if (minified.test(topLevel)) {
                const topObject = window[topLevel];
                if (topObject && topObject.prototype) {
                  for (let secLevel in topObject.prototype) {
                    try {
                      if (minified.test(secLevel)) {
                        const item = topObject.prototype[secLevel];
                        if (item && typeof item === 'function') {
                          const funcStr = item.toString();
                          const match = reVersion.exec(funcStr);
                          if (match) {
                            return match[1];
                          }
                        }
                      }
                    } catch (e) {}
                  }
                }
              }
            } catch (e) {}
          }

          const scripts = document.getElementsByTagName('script');
          for (let s of scripts) {
            const m = s.textContent.match(/[0-9a-f]{40}/i);
            if (m) return m[0];
          }

          return '';
        })();
      ''');
      final version = versionResult.toString().replaceAll('"', '').trim();
      developer.log('Extracted version v: $version', name: 'IntelLogin');

      if (csrfToken == null || csrfToken.isEmpty) {
        setState(() {
          _isExtracting = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Kein csrftoken gefunden. Bitte zuerst bei Intel einloggen.',
              ),
            ),
          );
        }
        return;
      }

      if (version.isEmpty) {
        setState(() {
          _isExtracting = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Konnte Intel-Versionsparameter (v) nicht ermitteln.',
              ),
            ),
          );
        }
        return;
      }

      final session = IntelSession(
        sessionId: cookieString,
        csrfToken: csrfToken,
        createdAt: DateTime.now(),
      );

      if (mounted) {
        Navigator.of(context).pop((session, version));
      }
    } catch (e) {
      setState(() {
        _isExtracting = false;
      });
      developer.log('Error extracting session: $e', name: 'IntelLogin');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Fehler beim Extrahieren: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Intel Login'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            tooltip: 'Session übernehmen',
            onPressed: _extractSessionAndFinish,
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading || _isExtracting)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
