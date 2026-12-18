import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../api.dart';

/// Opens one of the website's own pages inside the app, already signed in.
/// Used for the modules whose accounting logic stays 100% on the server (purchase, journal, reports ...).
class WebPageScreen extends StatefulWidget {
  final String title;
  final String page; // e.g. purchase.php
  const WebPageScreen({super.key, required this.title, required this.page});
  @override
  State<WebPageScreen> createState() => _WebPageScreenState();
}

class _WebPageScreenState extends State<WebPageScreen> {
  late final WebViewController _c;
  bool _loading = true;
  String? _err;
  DateTime? _lastRelogin;

  static const _css =
      "nav.navbar{display:none!important} footer{display:none!important} body{padding-top:0!important} html{-webkit-text-size-adjust:100%}";

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..enableZoom(true)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (url) {
          if (mounted) setState(() => _loading = true);
          _checkSessionExpired(url);
        },
        onPageFinished: (url) async {
          try {
            await _c.runJavaScript(
                "(function(){var s=document.createElement('style');s.innerHTML='$_css';document.head.appendChild(s);})();");
          } catch (_) {}
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) {
            if (mounted) setState(() { _err = 'Could not load the page: ${e.description}'; _loading = false; });
          }
        },
      ));
    _open();
  }

  Future<void> _open([String? page]) async {
    try {
      setState(() { _err = null; _loading = true; });
      final r = await Api.post('auth/web-ticket', {});
      final url = Uri.parse('${Api.baseUrl}/api/web_login.php').replace(queryParameters: {'ticket': '${r['ticket']}', 'to': page ?? widget.page});
      await _c.loadRequest(url);
    } catch (e) {
      if (mounted) setState(() { _err = e.toString(); _loading = false; });
    }
  }

  /// The website's own session may expire; if it sends us to the login page, sign in again silently.
  void _checkSessionExpired(String url) {
    final u = Uri.tryParse(url);
    if (u == null) return;
    final p = u.path;
    if (p.endsWith('/index.php') && !p.contains('/api/')) {
      final now = DateTime.now();
      if (_lastRelogin != null && now.difference(_lastRelogin!).inSeconds < 15) return;
      _lastRelogin = now;
      _open();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (await _c.canGoBack()) {
            await _c.goBack();
          } else if (context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.title),
            actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: () => _c.reload())],
            bottom: _loading ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3)) : null,
          ),
          body: _err != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_err!, textAlign: TextAlign.center),
                      const SizedBox(height: 14),
                      FilledButton(onPressed: _open, child: const Text('Try again')),
                    ]),
                  ),
                )
              : WebViewWidget(controller: _c),
        ),
      );
}
