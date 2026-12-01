import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../domain/intel_session.dart';

class IntelLoginPage extends ConsumerStatefulWidget {
  const IntelLoginPage({super.key});

  @override
  ConsumerState<IntelLoginPage> createState() => _IntelLoginPageState();
}

class _IntelLoginPageState extends ConsumerState<IntelLoginPage> {
  late final WebViewController _controller;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (url) {
            setState(() {
              _isLoading = false;
            });
          },
        ),
      )
      ..loadRequest(Uri.parse('https://intel.ingress.com'));
  }

  Future<void> _extractSessionAndFinish() async {
    try {
      final cookieResult = await _controller.runJavaScriptReturningResult(
        'document.cookie',
      );
      final cookieString = cookieResult.toString().replaceAll('"', '');

      String? csrfToken;
      for (final part in cookieString.split(';')) {
        final pair = part.trim().split('=');
        if (pair.length == 2 && pair[0] == 'csrftoken') {
          csrfToken = pair[1];
        }
      }

      final versionResult = await _controller.runJavaScriptReturningResult('''
        (function() {
          const scripts = document.getElementsByTagName('script');
          for (let s of scripts) {
            const m = s.textContent.match(/[0-9a-f]{40}/i);
            if (m) return m[0];
          }
          return '';
        })();
      ''');
      final version = versionResult.toString().replaceAll('"', '').trim();

      if (csrfToken == null || csrfToken.isEmpty) {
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

      final session = IntelSession(
        sessionId: cookieString,
        csrfToken: csrfToken,
        createdAt: DateTime.now(),
      );

      if (mounted) {
        Navigator.of(context).pop((session, version));
      }
    } catch (e) {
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
          if (_isLoading) const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}
